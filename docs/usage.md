# Using ClipboardSnapper

[ClipboardSnapper](../README.md#documentation)

## Use the app

1. Choose a **Save folder** by entering an absolute path or selecting **Browse**.
   The default is `Pictures\ClipboardSnapper`. **Open Folder** creates and opens
   the selected directory.
2. Choose **PNG**, **JPEG**, or **BMP**. JPEG shows a **Quality (1–100)** slider,
   defaulting to **90**; PNG and BMP hide it. Then press **Start**. The status changes
   from **Ready** to **Monitoring**. Existing clipboard content is not saved;
   copy a new image after starting. Text and file-list clipboard content are ignored.
3. A completed save shows **Image saved**, updates the preview, and adds a **Saved**
   row with its local save time. **Save failed** and **Failed** rows expose the
   reason; select **Details** for the full path, time, and exception message.
4. Press **Stop** to stop accepting clipboard changes. Images already being read
   or saved finish in the background. The image format and JPEG quality controls
   stay disabled while monitoring starts, runs or stops. After Stop completes,
   edit them for the next run; already accepted images keep their original options.
   Stop before changing the folder or filename rules as well.
5. **Clear History**, next to **Recent files**, clears the current session's list,
   preview, queue rows/completed totals, image captions and success/failure messages. It works while monitoring
   or stopped and returns the screen to empty guidance. **Saved files are kept**;
   the Windows clipboard and its history are unchanged. Monitoring and pending
   saves continue. Previously accepted images finish saving without returning to
   the cleared screen; images copied after Clear appear normally. This is a screen
   cleanup action, not secure deletion. Folder settings, filename presets and
   numbering state are kept.

The UI language, save folder, image format, JPEG quality, filename formula, active
preset and saved user presets are remembered in `config.ini` beside the executable.
The latest 100 history rows are session-only. Files remain on disk.
Closing the window waits for accepted reads and writes to finish. JPEG images
are composited onto white because JPEG cannot store transparency. Failed writes
use temporary files and do not expose a partially written final image.
JPEG quality is passed to `BitmapEncoder` as the `ImageQuality` option, dividing
the integer slider value by 100 to produce a single-precision value from 0.01 to
1.0. It is not applied to PNG or BMP.

## Save queue and processing status

**Save queue** lists each accepted capture with its acceptance time, frozen format,
and Reading → Waiting → Saving → Saved/failure state. Completed rows keep the
filename or failure explanation; **Details** exposes the full path and original
diagnostics. A capture number identifies a job before its filename is available.
The view retains up to 100 completed jobs plus all active jobs.

It also shows **Reading** (clipboard acquisition/checks), **Waiting**
(images queued for the writer), and **Saving** (encoding and writing). An
indeterminate indicator appears while any work is active; it is not a percentage
or an estimate of remaining time. When monitoring is idle it says **Waiting for
new images**. After **Stop**, **Finishing accepted work** remains visible until
all accepted reads and saves finish, then changes to **All accepted work finished**.
If a native clipboard provider is blocking acquisition, **Stopping monitoring**
shows that Stop was requested but is waiting for the capture thread to respond;
it does not claim monitoring has already stopped.

**Saved / Failed** totals belong to the current history generation: they start at
zero on launch, remain across Start/Stop, and reset on **Clear History**. Failure
counts distinguish read errors, captures rejected by the existing busy limits,
and save errors. Text and other non-image clipboard content do not count as
successes or failures. Failure reasons remain in **Recent files → Details**.

Clearing leaves Reading/Waiting/Saving unchanged and lets those jobs finish.
The cleared queue rows are hidden, including older active captures. Their older
results neither repopulate queue/history/preview nor increase the new totals; captures accepted after Clear count normally. Stored images and Windows
clipboard contents are unchanged. The recent list is limited to 100 rows, so its
size need not equal the cumulative totals. Language changes translate the queue
without resetting work or totals. Queue statistics are session-only.

Capture and writer threads update only bounded job metadata and counters under a brief lock; they
never wait for UI rendering or invoke UI callbacks. The existing 250 ms display
timer samples a consistent snapshot and skips unchanged values. Short-lived
stages may finish between display updates. The display does not change existing
read concurrency, queue capacity, rejection or accepted-save policies. Queue
cancellation/reordering/retry controls are outside this feature; final visual
placement remains part of the later UI review (#2).

### Capture diagnostics

Start monitoring, then open **Capture diagnostics** beside the queue title.
The separate window leaves file details accessible. It starts empty and refreshes every 250 ms, showing up to 512 events
newest first. Closing it discards the trace. No diagnostic events are collected
while it is closed. Normal save history and failure details are independent.
The trace includes local time, clipboard sequence, format checks, retry errors
and save outcomes. It contains no clipboard payload.

## Single-instance launch

Launching the same published executable again activates the existing window.
A minimized window is restored; a maximized window stays maximized. Activation
does not resize or recenter the window, reload settings, restart monitoring, or
clear history, previews, counters or accepted saves. Windows foreground rules
still apply; if foreground activation is denied, the app requests a taskbar flash.

A temporary launch process uses the Windows App SDK `AppInstance` API to forward
activation and exits without creating another app window, clipboard monitor,
save worker or preference writer. Forwarding is awaited while pumping STA
messages, with a bounded timeout. An existing window is checked for responsiveness
before forwarding; a live but unreachable owner produces a startup error rather
than another independent instance. Startup errors use the Windows
UI language and available translation packs, with original diagnostic text.

Requests received during startup are handled by the existing instance. During
shutdown they do not cancel closing or interrupt accepted-work/settings completion;
the forwarding process exits and the existing app continues closing. Launch again
after it closes to start a fresh session. Normal exit and crashes release ownership;
if an owner exits during redirection, registration is retried a bounded number of times.

The scope follows the SDK's unpackaged application identity, not a machine-wide
restriction. Repeated launches of the same executable are coordinated. Copies in
other directories and other app versions are not promised to share an owner; keep
their portable configuration and update lifecycles separate. Cross-user/session
coordination is not claimed. Both folder and single-file artifacts use this
activation policy; automatic updates remain a separate feature.

Implementation reference: [Microsoft's C# / WinUI 3 single-instance guide](https://learn.microsoft.com/en-us/windows/apps/windows-app-sdk/applifecycle/applifecycle-single-instance).

## Window and processing behavior

The initial outer window targets **1300 × 860 physical pixels** and is centered
on the work area of the monitor containing the pointer. The work area excludes
the taskbar; the requested size is clamped to it. AppWindow and DisplayArea APIs
already use physical pixels, so the target is not multiplied by the DPI scale.
The manifest enables PerMonitorV2 awareness. XAML uses logical units: at 150%
scale, 1300 physical pixels correspond to roughly 867 logical units before window
chrome is accounted for. Settings stack below 850 logical units. Scrolling keeps
content accessible in small windows; resizing and maximizing remain enabled.

Clipboard access runs on a dedicated dispatcher thread. A separate background
worker encodes and saves images, then publishes results without awaiting the UI.
UI updates are batched every 250 ms, the virtualized list is bounded, and preview
decoding is limited to about 1024 × 768 pixels. Only the latest completed save is
previewed; preview errors do not change the save result.
Each clipboard change receives a session generation before any asynchronous read.
Clear advances that generation and resets presentation metadata without touching
the save queue. Results are checked when published and again when the UI drains
them. Preview success/error completions also check generation and latest-image
identity; an in-progress preview is cancelled on Clear. Old reads, saves and
preview loads cannot repopulate the screen or overwrite a newer preview.

Internal buffers are bounded. If images arrive faster than they can be read or
saved, the app reports a failure rather than silently discarding a capture.
Individual clipboard streams are limited to 128 MB and decoded images to 64
megapixels. Clipboard interop errors are retried up to four times while the
original clipboard content is still current. **Read failed** details show the
failed operation and HRESULT. There is no app-specific
filter, queue management screen, tray integration, or automatic updater.
