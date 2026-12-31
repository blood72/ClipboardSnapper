using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

// A real delayed clipboard owner lets UI tests hold acquisition without changing the app.
public static class DelayedClipboard
{
    private static readonly ManualResetEvent Ready = new ManualResetEvent(false);
    private static DelayedData current;
    private static DataObject image;
    private static int generation;

    [DllImport("user32.dll")]
    private static extern uint GetClipboardSequenceNumber();

    private static void Log(string operation)
    {
        Console.WriteLine("{0:O} delayed clipboard {1} sequence={2}",
            DateTime.UtcNow, operation, GetClipboardSequenceNumber());
    }

    private static void Publish()
    {
        current = new DelayedData(image, ++generation);
        Clipboard.SetDataObject(current, false);
        Log("published #" + generation);
    }

    // Replace the OLE object without tearing down the previous owner's STA.
    public static void PublishNext()
    {
        control.Invoke(new Action(Publish));
    }

    public static bool IsReading { get { return current != null && current.Reading; } }

    private static Thread thread;
    private static Control control;
    private static ApplicationContext context;
    private static Exception error;

    public static void Start()
    {
        Log("Start");
        Ready.Reset(); error = null;
        thread = new Thread(() =>
        {
            try
            {
                using (var bitmap = new Bitmap(32, 24))
                using (var graphics = Graphics.FromImage(bitmap))
                using (var owner = new Control())
                using (var loop = new ApplicationContext())
                {
                    graphics.Clear(Color.CornflowerBlue);
                    control = owner; context = loop;
                    var handle = owner.Handle;
                    image = new DataObject();
                    image.SetImage(bitmap);
                    Publish();
                    Ready.Set();
                    Application.Run(loop);
                }
            }
            catch (Exception exception) { error = exception; Ready.Set(); }
        });
        thread.IsBackground = true;
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        if (!Ready.WaitOne(5000)) throw new TimeoutException("Delayed clipboard owner did not start.");
        if (error != null) throw new InvalidOperationException("Delayed clipboard setup failed.", error);
    }

    public static void Complete() { if (current != null) current.Release.Set(); }
    public static void Stop()
    {
        Log("Stop");
        Complete();
        if (control != null && !control.IsDisposed)
            control.BeginInvoke(new Action(() => context.ExitThread()));
        if (thread != null && !thread.Join(5000)) throw new TimeoutException("Delayed clipboard owner did not exit.");
        control = null; context = null; thread = null;
        current = null; image = null;
        Log("stopped");
    }

    private sealed class DelayedData : IDataObject
    {
        private readonly DataObject data;
        private readonly int id;
        public readonly ManualResetEvent Release = new ManualResetEvent(false);
        public volatile bool Reading;
        public DelayedData(DataObject data, int id) { this.data = data; this.id = id; }
        public object GetData(string format, bool autoConvert)
        {
            Log("GetData #" + id + " " + format);
            Reading = true;
            try
            {
                if (!Release.WaitOne(15000)) throw new TimeoutException("UI test did not release the clipboard image.");
            }
            finally { Reading = false; }
            return data.GetData(format, autoConvert);
        }
        public object GetData(string format) { return GetData(format, true); }
        public object GetData(Type format) { return GetData(format.FullName, true); }
        public bool GetDataPresent(string format, bool autoConvert) { return data.GetDataPresent(format, autoConvert); }
        public bool GetDataPresent(string format) { return data.GetDataPresent(format); }
        public bool GetDataPresent(Type format) { return data.GetDataPresent(format); }
        public string[] GetFormats(bool autoConvert) { return data.GetFormats(autoConvert); }
        public string[] GetFormats() { return data.GetFormats(); }
        public void SetData(string format, bool autoConvert, object value) { data.SetData(format, autoConvert, value); }
        public void SetData(string format, object value) { data.SetData(format, value); }
        public void SetData(Type format, object value) { data.SetData(format, value); }
        public void SetData(object value) { data.SetData(value); }
    }
}
