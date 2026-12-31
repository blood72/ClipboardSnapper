using System.Runtime.InteropServices;
using ClipboardSnapper;

internal static class ClipboardReadContracts
{
    private const int ClipboardCannotOpen = unchecked((int)0x800401D0);

    public static async Task RunAsync()
    {
        var trace = new CaptureTrace();
        for (uint i = 0; i < 513; i++) trace.Record(i, "Saved");
        var snapshot = trace.TakeSnapshotIfChanged();
        Check.That(snapshot is { Length: 512 } && snapshot[0].EndsWith("#1 Saved") &&
            snapshot[^1].EndsWith("#512 Saved"), "Unexpected trace retention.");
        Check.That(trace.TakeSnapshotIfChanged() is null, "Unchanged trace refreshed.");
        trace.Record(513, "Pending");
        trace.Dispose();
        trace.Record(514, "Late");
        Check.That(trace.TakeSnapshotIfChanged() is null, "Closed trace retained events.");
        using var reopened = new CaptureTrace();
        reopened.Record(515, "New");
        Check.That(reopened.TakeSnapshotIfChanged()!.Single().EndsWith("#515 New"), "Stale events on reopen.");

        const uint sequence = 17;
        var failure = new COMException("", ClipboardCannotOpen);
        var image = new byte[] { 12, 34 };
        var reads = 0;
        var recovered = await ClipboardReadRetry.ReadAsync(sequence, () => sequence, () =>
        {
            if (++reads == 1) throw failure;
            return Task.FromResult<byte[]?>(image);
        });
        Check.That(reads == 2 && ReferenceEquals(recovered, image), "The original image did not recover after a clipboard COM error.");

        reads = 0;
        var reported = new List<Exception>();
        var missing = ClipboardReadRetry.ReadAsync(sequence, () => sequence, () =>
        {
            if (++reads == 1) throw failure;
            return Task.FromResult<byte[]?>(null);
        }, report: (_, error) => reported.Add(error));
        await ExpectFailureAsync(missing, failure);
        Check.That(reads == 5 && reported.Single() == failure, "Missing Bitmap swallowed the initial COM failure.");

        var flushed = await ClipboardReadRetry.ReadAsync(sequence, () => sequence + 1,
            () => Task.FromResult<byte[]?>(null), () => true);
        Check.That(flushed is null, "A superseded native hint produced a spurious failure.");

        var text = await ClipboardReadRetry.ReadAsync(sequence, () => sequence,
            () => Task.FromResult<byte[]?>(null), () => false);
        Check.That(text is null, "Plain text should be ignored.");

        reads = 0;
        var delayed = ClipboardReadRetry.ReadAsync(sequence, () => sequence,
            () => Task.FromResult<byte[]?>(++reads == 1 ? null : image), () => true);
        var fresh = ClipboardReadRetry.ReadAsync(sequence + 1, () => sequence + 1,
            () => Task.FromResult<byte[]?>([56]));
        Check.That(fresh.IsCompletedSuccessfully && (await fresh)![0] == 56, "Backoff blocked a new capture.");
        Check.That(ReferenceEquals(await delayed, image) && reads == 2, "Delayed Bitmap did not recover.");

        // Replace the clipboard after the failed attempt has entered its retry delay.
        reads = 0;
        var sequenceChecks = 0;
        var replaced = ClipboardReadRetry.ReadAsync(sequence, () => ++sequenceChecks == 1 ? sequence : sequence + 1, () =>
        {
            if (++reads == 1) throw failure;
            return Task.FromResult<byte[]?>([56, 78]);
        });
        await ExpectFailureAsync(replaced, failure);
        Check.That(reads == 1 && sequenceChecks == 2, "A newer clipboard item was read for the earlier capture.");

        reads = 0;
        var exhausted = ClipboardReadRetry.ReadAsync(sequence, () => sequence, () => { reads++; throw failure; });
        await ExpectFailureAsync(exhausted, failure);
        Check.That(reads == 5, "Repeated clipboard errors did not stop at the retry limit.");

        reads = 0;
        var nonInteropFailure = new InvalidDataException("Image exceeds the size limit.");
        var invalid = ClipboardReadRetry.ReadAsync(sequence, () => sequence, () => { reads++; throw nonInteropFailure; });
        await ExpectFailureAsync(invalid, nonInteropFailure);
        Check.That(reads == 1, "Permanent image validation errors must not retry.");
    }

    private static async Task ExpectFailureAsync(Task task, Exception expected)
    {
        try { await task; }
        catch (Exception exception) when (ReferenceEquals(exception, expected)) { return; }
        throw new InvalidOperationException("Expected the original clipboard read error.");
    }
}
