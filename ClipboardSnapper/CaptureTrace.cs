namespace ClipboardSnapper;

// A diagnostics window owns one session. A writer racing with close cannot repopulate it.
internal sealed class CaptureTrace : IDisposable
{
    private readonly Queue<string> _events = new();
    private bool _closed;
    private bool _changed;

    public void Record(uint sequence, string stage)
    {
        lock (_events)
        {
            if (_closed) return;
            if (_events.Count == 512) _events.Dequeue();
            _events.Enqueue($"{DateTimeOffset.Now:HH:mm:ss.fff} #{sequence} {stage}");
            _changed = true;
        }
    }

    public string[]? TakeSnapshotIfChanged()
    {
        lock (_events)
        {
            if (!_changed) return null;
            _changed = false;
            return _events.ToArray();
        }
    }

    public void Dispose()
    {
        lock (_events)
        {
            _closed = true;
            _changed = false;
            _events.Clear();
        }
    }
}
