# Runs inside FeatureSmoke.ps1 against the real published app.
Add-Type @'
using System;
using System.IO;
using System.Drawing;
using System.Windows.Forms;
using System.Runtime.InteropServices;
public static class InstanceFixture {
    [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr handle);
    [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr handle);
    [DllImport("user32.dll", SetLastError = true)] private static extern bool OpenClipboard(IntPtr owner);
    [DllImport("user32.dll")] private static extern bool EmptyClipboard();
    [DllImport("user32.dll")] private static extern bool CloseClipboard();
    [DllImport("user32.dll", SetLastError = true)] private static extern IntPtr SetClipboardData(uint format, IntPtr data);
    [DllImport("kernel32.dll")] private static extern IntPtr GlobalAlloc(uint flags, UIntPtr size);
    [DllImport("kernel32.dll")] private static extern IntPtr GlobalLock(IntPtr memory);
    [DllImport("kernel32.dll")] private static extern bool GlobalUnlock(IntPtr memory);
    [DllImport("kernel32.dll")] private static extern IntPtr GlobalFree(IntPtr memory);

    public static void CopyImage()
    {
        // Publish one complete native DIB; do not generate additional OLE delayed-render/flush changes.
        using (var bitmap = new Bitmap(32, 24))
        using (var graphics = Graphics.FromImage(bitmap))
        using (var stream = new MemoryStream())
        using (var owner = new Control())
        {
            graphics.Clear(Color.CornflowerBlue);
            bitmap.Save(stream, System.Drawing.Imaging.ImageFormat.Bmp);
            var bytes = stream.ToArray();
            var memory = GlobalAlloc(2, (UIntPtr)(uint)(bytes.Length - 14));
            if (memory == IntPtr.Zero) throw new InvalidOperationException("Could not allocate the native image fixture.");
            try
            {
                var pointer = GlobalLock(memory);
                if (pointer == IntPtr.Zero) throw new InvalidOperationException("Could not lock the native image fixture.");
                try { Marshal.Copy(bytes, 14, pointer, bytes.Length - 14); }
                finally { GlobalUnlock(memory); }
                if (!OpenClipboard(owner.Handle)) throw new System.ComponentModel.Win32Exception();
                try
                {
                    if (!EmptyClipboard() || SetClipboardData(8, memory) == IntPtr.Zero)
                        throw new System.ComponentModel.Win32Exception();
                    memory = IntPtr.Zero; // Windows owns CF_DIB memory after a successful transfer.
                }
                finally { CloseClipboard(); }
            }
            finally { if (memory != IntPtr.Zero) GlobalFree(memory); }
        }
    }
}
'@ -ReferencedAssemblies System.Windows.Forms,System.Drawing
$instanceLaunches = [Collections.Generic.List[Diagnostics.Process]]::new()
function Launch-Again {
    $launch = Start-Process (Join-Path $publish 'ClipboardSnapper.exe') -WorkingDirectory $testFolder -PassThru
    $instanceLaunches.Add($launch)
    return $launch
}
function Assert-Forwarded($Launch, [int]$OwnerId, [IntPtr]$OwnerWindow) {
    $deadline = [DateTime]::UtcNow.AddSeconds(20)
    while (-not $Launch.HasExited -and [DateTime]::UtcNow -lt $deadline) {
        $Launch.Refresh()
        if (-not $Launch.HasExited -and $Launch.MainWindowHandle -ne [IntPtr]::Zero) {
            throw "Repeated launch created its own window: PID $($Launch.Id)."
        }
        Start-Sleep -Milliseconds 25
    }
    if (-not $Launch.WaitForExit(1000)) { throw 'The activation forwarding process did not exit.' }
    if ($Launch.ExitCode -ne 0) { throw "Activation forwarding exited with $($Launch.ExitCode)." }
    $process.Refresh()
    if ($process.HasExited -or $process.Id -ne $OwnerId -or $process.MainWindowHandle -ne $OwnerWindow) {
        throw 'Repeated launch replaced the existing application owner/window.'
    }
    $owners = @(Get-Process -Name ClipboardSnapper -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -eq (Join-Path $publish 'ClipboardSnapper.exe') -and $_.MainWindowHandle -ne [IntPtr]::Zero })
    if ($owners.Count -ne 1 -or $owners[0].Id -ne $OwnerId) { throw 'More than one application owner remained.' }
}
function Test-PendingImage {
    return [DelayedClipboard]::IsReading -and (Find-Control 'QueueActivity').Current.Name.StartsWith('Reading: 1 ·')
}

function Repeat-Launch {
    Assert-Forwarded (Launch-Again) $process.Id $process.MainWindowHandle
}

$scopeFolder = Join-Path $env:RUNNER_TEMP ('ClipboardSnapper-instance-copy-' + [Guid]::NewGuid().ToString('N'))
$copyProcess = $null
try {
    Commit-Folder $testFolder
    Select-Format 'PNG'
    Clear-History
    $ownerId = $process.Id
    $ownerWindow = $process.MainWindowHandle
    $baselineConfig = Read-Config
    # An externally edited preference must not be loaded or rewritten by repeated launches.
    $externalConfig = $baselineConfig.Replace('ImageFormat=PNG', 'ImageFormat=BMP') + "`r`n[SingleInstanceTest]`r`nMarker=keep`r`n"
    [IO.File]::WriteAllText($config, $externalConfig)
    Repeat-Launch
    if ((Read-Config) -ne $externalConfig -or (Format-Value) -ne 'PNG' -or
        (Find-Control 'MonitoringStatus').Current.Name -ne 'Ready') {
        throw 'Repeated launch loaded, changed, or reinitialized the existing preferences/session.'
    }
    [IO.File]::WriteAllText($config, $baselineConfig)

    # A forwarding launch must activate the owner without reinitializing external language files.
    $heldLanguages = Join-Path $testFolder 'held instance language files'
    Move-Item (Join-Path $publish 'lang') $heldLanguages
    try {
        Repeat-Launch
        if ((Find-Control 'StartButton').Current.Name -ne 'Start' -or (Read-Config) -ne $baselineConfig) {
            throw 'Repeated activation depended on external language files or reset the loaded session.'
        }
    } finally { Move-Item $heldLanguages (Join-Path $publish 'lang') }

    $windowPattern = [System.Windows.Automation.WindowPattern]$root.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
    $normalBounds = [DesktopNative+Rect]::new()
    [void][DesktopNative]::GetWindowRect($ownerWindow, [ref]$normalBounds)
    $windowPattern.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Minimized)
    Wait-For { [DesktopNative]::IsIconic($ownerWindow) } 'minimized existing window'
    Repeat-Launch
    Wait-For { -not [DesktopNative]::IsIconic($ownerWindow) } 'existing window restored by repeated launch'
    $restoredBounds = [DesktopNative+Rect]::new()
    [void][DesktopNative]::GetWindowRect($ownerWindow, [ref]$restoredBounds)
    if ($normalBounds.Left -ne $restoredBounds.Left -or $normalBounds.Top -ne $restoredBounds.Top -or
        $normalBounds.Right -ne $restoredBounds.Right -or $normalBounds.Bottom -ne $restoredBounds.Bottom) {
        throw 'Repeated activation resized or recentered the restored window.'
    }
    $windowPattern.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Maximized)
    Wait-For { [DesktopNative]::IsZoomed($ownerWindow) } 'maximized existing window'
    Repeat-Launch
    if (-not [DesktopNative]::IsZoomed($ownerWindow)) { throw 'Repeated launch lost the maximized state.' }
    $windowPattern.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Minimized)
    Wait-For { [DesktopNative]::IsIconic($ownerWindow) } 'minimized previously maximized window'
    Repeat-Launch
    Wait-For { -not [DesktopNative]::IsIconic($ownerWindow) -and [DesktopNative]::IsZoomed($ownerWindow) } 'restore retains previous maximized state'
    $windowPattern.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Normal)

    Clear-History
    Start-Monitoring
    $beforeImages = @(Get-ChildItem $testFolder -Filter '*.png').Count
    [InstanceFixture]::CopyImage()
    Wait-For { (Find-Control 'QueueOutcomes').Current.Name -eq 'Saved: 1 · Failed: 0' -and $null -ne (Find-Control 'PreviewImage') } 'first monitored image and preview'
    $caption = (Find-Control 'PreviewCaption').Current.Name
    $monitorConfig = Read-Config
    $clipboardSequence = [DesktopNative]::GetClipboardSequenceNumber()
    $burst = @(1..3 | ForEach-Object { Launch-Again })
    foreach ($launch in $burst) { Assert-Forwarded $launch $ownerId $ownerWindow }
    if ((Read-Config) -ne $monitorConfig -or [DesktopNative]::GetClipboardSequenceNumber() -ne $clipboardSequence -or
        (Find-Control 'MonitoringStatus').Current.Name -ne 'Monitoring' -or
        (Find-Control 'QueueOutcomes').Current.Name -ne 'Saved: 1 · Failed: 0' -or
        (Find-Control 'PreviewCaption').Current.Name -ne $caption -or $null -eq (Find-Control 'PreviewImage') -or
        $null -eq (Find-Name (Find-Control 'HistoryList') 'Saved')) {
        throw 'Repeated launches reset monitoring/history/preview/counters/settings or touched the clipboard.'
    }
    [InstanceFixture]::CopyImage()
    Wait-For { (Find-Control 'QueueOutcomes').Current.Name -eq 'Saved: 2 · Failed: 0' } 'monitoring continues after repeated launches'
    if (@(Get-ChildItem $testFolder -Filter '*.png').Count -ne $beforeImages + 2) { throw 'Duplicate instances saved the same image independently.' }

    [DelayedClipboard]::Start()
    try {
        Wait-For { Test-PendingImage } 'accepted delayed image during monitoring'
        Repeat-Launch
        if ((Find-Control 'MonitoringStatus').Current.Name -ne 'Monitoring' -or
            -not (Test-PendingImage)) { throw 'Forwarding interrupted the accepted read.' }
        [DelayedClipboard]::Complete()
        Wait-For { (Find-Control 'QueueOutcomes').Current.Name -eq 'Saved: 3 · Failed: 0' } 'accepted image saved after activation'

        [DelayedClipboard]::PublishNext()
        Wait-For { Test-PendingImage } 'accepted read before closing'
        if (@(Get-ChildItem $testFolder -Filter '*.png').Count -ne $beforeImages + 3) { throw 'Unexpected file count before shutdown.' }
        ([System.Windows.Automation.WindowPattern]$root.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)).Close()
        Wait-For { (Find-Control 'MonitoringStatus').Current.Name -eq 'Finishing saves' } 'existing shutdown drains accepted work'
        Repeat-Launch
        if (-not [DelayedClipboard]::IsReading -or (Find-Control 'MonitoringStatus').Current.Name -ne 'Finishing saves') { throw 'Repeated launch cancelled shutdown.' }
        [DelayedClipboard]::Complete()
        if (-not $process.WaitForExit(15000) -or $process.ExitCode -ne 0) { throw 'Owner did not finish shutdown normally.' }
        $script:root = $null
        if (@(Get-ChildItem $testFolder -Filter '*.png').Count -ne $beforeImages + 4) { throw 'Shutdown lost or duplicated accepted work.' }
    } finally { [DelayedClipboard]::Complete(); [DelayedClipboard]::Stop() }
    Start-App

    # Startup races: none of the launches begins with an existing application owner.
    Close-App
    $racing = @(1..4 | ForEach-Object { Launch-Again })
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    $winner = $null
    do {
        foreach ($candidate in $racing) {
            $candidate.Refresh()
            if (-not $candidate.HasExited -and $candidate.MainWindowHandle -ne [IntPtr]::Zero) {
                if ($null -ne $winner -and $candidate.Id -ne $winner.Id) { throw 'Simultaneous launch created multiple windows.' }
                $winner = $candidate
            }
        }
        if ($null -ne $winner) { break }
        Start-Sleep -Milliseconds 25
    } while ([DateTime]::UtcNow -lt $deadline)
    if ($null -eq $winner) { throw 'Simultaneous launch did not produce an owner window.' }
    $script:process = $winner
    $script:root = [System.Windows.Automation.AutomationElement]::FromHandle($winner.MainWindowHandle)
    foreach ($launch in $racing) {
        if ($launch.Id -ne $winner.Id) { Assert-Forwarded $launch $winner.Id $winner.MainWindowHandle }
    }
    Wait-For { (Find-Control 'FormatPicker').Current.IsEnabled -and (Find-Control 'MonitoringStatus').Current.Name -eq 'Ready' } 'single owner ready after simultaneous startup'
    Repeat-Launch

    # The crash fixture has no accepted image jobs; only the app started by this test is terminated.
    Stop-Process -Id $process.Id
    if (-not $process.WaitForExit(15000)) { throw 'Crash fixture did not exit.' }
    $script:root = $null
    Start-App
    Repeat-Launch

    # Suspend only our idle test owner, including its activation threads, to exercise a live unreachable owner.
    $unresponsiveConfig = Read-Config
    $unresponsiveFiles = @(Get-ChildItem $testFolder -File).Count
    $ownerHandle = $process.Handle
    if ([InstanceFixture]::NtSuspendProcess($ownerHandle) -ne 0) { throw 'Could not suspend the idle test owner.' }
    try {
        $unreachable = Launch-Again
        # Avoid querying the suspended owner's UI providers in timeout diagnostics.
        $deadline = [DateTime]::UtcNow.AddSeconds(20)
        do {
            $unreachable.Refresh()
            if ($unreachable.HasExited -or $unreachable.MainWindowHandle -ne [IntPtr]::Zero) { break }
            Start-Sleep -Milliseconds 100
        } while ([DateTime]::UtcNow -lt $deadline)
        if ($unreachable.HasExited -or $unreachable.MainWindowHandle -eq [IntPtr]::Zero) {
            throw 'The live-owner activation attempt did not show its bounded failure dialog.'
        }
        $errorWindow = $unreachable.MainWindowHandle
        $class = [Text.StringBuilder]::new(256)
        [void][DesktopNative]::GetClassName($errorWindow, $class, $class.Capacity)
        if ($class.ToString() -ne '#32770') { throw 'Unreachable owner caused another application window instead of an error dialog.' }
        $errorRoot = [System.Windows.Automation.AutomationElement]::FromHandle($errorWindow)
        $deadline = [DateTime]::UtcNow.AddSeconds(5)
        do {
            $errorControls = $errorRoot.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $errorText = ($errorControls | ForEach-Object { $_.Current.Name }) -join ' | '
            if ($errorText.Contains('ClipboardSnapper')) { break }
            Start-Sleep -Milliseconds 100
        } while ([DateTime]::UtcNow -lt $deadline)
        if (-not $errorText.Contains('ClipboardSnapper')) {
            throw "The forwarding failure did not explain the application error. Dialog controls: $errorText"
        }
        # Native message-box controls can be nested text peers without an Invoke pattern.
        # Dismiss the verified diagnostic dialog using its standard window-close message.
        [void][DesktopNative]::SendMessage($errorWindow, 0x10, [IntPtr]::Zero, [IntPtr]::Zero)
        if (-not $unreachable.WaitForExit(15000) -or $unreachable.ExitCode -ne 1) { throw 'Unreachable-owner launch did not report a nonzero exit.' }
        if ((Read-Config) -ne $unresponsiveConfig -or @(Get-ChildItem $testFolder -File).Count -ne $unresponsiveFiles) {
            throw 'Failed forwarding wrote preferences or created capture files.'
        }
    } finally {
        if ([InstanceFixture]::NtResumeProcess($ownerHandle) -ne 0) { throw 'Could not resume the idle test owner.' }
    }
    Repeat-Launch

    # Observe the SDK identity boundary rather than assuming a global cross-directory mutex.
    [void](New-Item -ItemType Directory -Path $scopeFolder)
    Copy-Item (Join-Path $publish '*') $scopeFolder -Recurse
    $copyConfig = Join-Path $scopeFolder 'config.ini'
    $copyConfigBefore = [IO.File]::ReadAllText($copyConfig)
    $copyProcess = Start-Process (Join-Path $scopeFolder 'ClipboardSnapper.exe') -WorkingDirectory $testFolder -PassThru
    $deadline = [DateTime]::UtcNow.AddSeconds(20)
    do {
        $copyProcess.Refresh()
        if ($copyProcess.HasExited -or $copyProcess.MainWindowHandle -ne [IntPtr]::Zero) { break }
        Start-Sleep -Milliseconds 25
    } while ([DateTime]::UtcNow -lt $deadline)
    if ($copyProcess.HasExited) {
        if ($copyProcess.ExitCode -ne 0 -or [IO.File]::ReadAllText($copyConfig) -ne $copyConfigBefore) { throw 'Copied executable failed activation or wrote its own preferences.' }
        Write-Output '::notice::AppInstance identity observation: a copy in another directory redirected to the original owner.'
    } else {
        if ($copyProcess.MainWindowHandle -eq [IntPtr]::Zero) { throw 'Copied executable did not finish startup.' }
        $copyRoot = [System.Windows.Automation.AutomationElement]::FromHandle($copyProcess.MainWindowHandle)
        $copyStatusCondition = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'MonitoringStatus')
        $copyFormatCondition = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'FormatPicker')
        Wait-For {
            $null -ne $copyRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $copyStatusCondition) -and
            $null -ne $copyRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $copyFormatCondition) -and
            $copyRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $copyFormatCondition).Current.IsEnabled
        } 'copied app loaded preferences and monitoring state'
        if ($copyRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $copyStatusCondition).Current.Name -ne 'Ready') { throw 'Copied app began monitoring automatically.' }
        ([System.Windows.Automation.WindowPattern]$copyRoot.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)).Close()
        if (-not $copyProcess.WaitForExit(15000) -or $copyProcess.ExitCode -ne 0) { throw 'Copied application did not close normally.' }
        Write-Output '::notice::AppInstance identity observation: separate executable directories have independent owners; neither copy auto-started monitoring.'
    }
    Repeat-Launch
    Clear-History
    Write-Output '::notice::Single-instance UI passed: forwarding processes exit without sampled windows, external config remains untouched, minimized/maximized restoration, unchanged owner/history/preview/counters/clipboard, no duplicate saves, delayed acquisition and closing drain, simultaneous startup, normal/crash relaunch, bounded live-owner timeout/error without competing work, and copied-directory SDK scope.'
} finally {
    [DelayedClipboard]::Complete(); [DelayedClipboard]::Stop()
    foreach ($launch in $instanceLaunches) {
        if ($launch.Id -ne $process.Id -and -not $launch.HasExited) { Stop-Process -Id $launch.Id; [void]$launch.WaitForExit(15000) }
    }
    if ($null -ne $copyProcess -and -not $copyProcess.HasExited) { Stop-Process -Id $copyProcess.Id; [void]$copyProcess.WaitForExit(15000) }
    if (Test-Path $scopeFolder) { Remove-Item $scopeFolder -Recurse -Force }
}
