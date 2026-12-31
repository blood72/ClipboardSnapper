using System.Runtime.InteropServices;

namespace ClipboardSnapper;

internal static class ClipboardReadRetry
{
    private const int ClipboardCannotOpen = unchecked((int)0x800401D0);
    private static readonly int[] DelaysMilliseconds = [50, 100, 200, 400];

    public static bool IsInteropError(Exception exception) =>
        exception is COMException || exception.HResult == ClipboardCannotOpen;

    public static async Task<byte[]?> ReadAsync(uint sequence, Func<uint> currentSequence, Func<Task<byte[]?>> read,
        Func<bool>? hasNativeBitmap = null, Action<int, Exception>? report = null)
    {
        Exception? firstError = null;
        var nativeHint = false;
        for (var attempt = 0; ; attempt++)
        {
            try
            {
                var bytes = await read();
                if (bytes is not null) return bytes;
                // Text copies stay quiet. A failed acquisition must never turn into an ignored read.
                if (firstError is null && !nativeHint)
                {
                    nativeHint = hasNativeBitmap?.Invoke() == true;
                    if (!nativeHint) return null;
                }
            }
            catch (Exception exception) when (IsInteropError(exception))
            {
                report?.Invoke(attempt + 1, exception);
                firstError ??= exception;
                if (attempt >= DelaysMilliseconds.Length) throw;
            }

            // SetImage/flush can replace a format hint before WinRT ever exposes an image.
            // Only an actual acquisition error belongs to that superseded notification.
            if (sequence == 0 || currentSequence() != sequence) break;
            if (attempt >= DelaysMilliseconds.Length)
            {
                if (firstError is null) throw UiMessage.Io("ClipboardImageUnavailable");
                break;
            }
            await Task.Delay(DelaysMilliseconds[attempt]);
            if (currentSequence() != sequence) break;
        }
        if (firstError is not null)
            System.Runtime.ExceptionServices.ExceptionDispatchInfo.Throw(firstError);
        return null;
    }
}
