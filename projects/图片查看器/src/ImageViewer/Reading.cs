using System.Collections.ObjectModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using ImageViewer.Core;

namespace ImageViewer;

public partial class MainWindow
{
    private readonly ObservableCollection<GalleryImageItem> _realized = [];
    private readonly ReadingCache _cache = new();
    private readonly DispatcherTimer _pressure = new() { Interval = TimeSpan.FromSeconds(2) };
    private readonly DispatcherTimer _settle = new() { Interval = TimeSpan.FromMilliseconds(160) };
    private long _budget = ReadingCache.Ceiling;
    private long _lastScroll;
    private int _direction;
    private bool _fast;
    private IndexRange _requested = new(0, -1);
    private bool Vertical => _orientation == LayoutOrientation.Vertical;
    private double Start => (Vertical ? GalleryScrollViewer.VerticalOffset : GalleryScrollViewer.HorizontalOffset) - GalleryPadding;
    private double Screen => Math.Max(1, Vertical ? GalleryScrollViewer.ViewportHeight : GalleryScrollViewer.ViewportWidth);

    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatus
    {
        public uint Size, Load;
        public ulong Total, Available, CommitTotal, CommitFree, VirtualTotal, VirtualFree, Extended;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatus status);

    private void InitReading()
    {
        GalleryItemsControl.ItemsSource = _realized;
        _pressure.Tick += (_, _) => CheckMemory();
        _settle.Tick += (_, _) =>
        {
            _settle.Stop();
            _fast = false;
            RequestVisible();
        };
    }

    private void Release(int i) => _galleryItems[i].ImageSource = null;

    private void CheckMemory()
    {
        var status = new MemoryStatus { Size = (uint)Marshal.SizeOf<MemoryStatus>() };
        if (!GlobalMemoryStatusEx(ref status)) return;
        long available = (long)Math.Min(status.Available, status.CommitFree);
        long previous = _budget;
        _budget = ReadingCache.Budget(available, _cache.Bytes);
        var visible = Range();
        _cache.Trim(_budget, visible, Release);
        // A formerly large visible image may need a smaller decode to make room for its neighbours.
        if (_cache.Bytes > _budget)
        {
            _cache.Trim(_budget, new IndexRange(0, -1), Release);
            RequestVisible();
        }
        else if (previous <= 256 * ReadingCache.MiB && _budget > 256 * ReadingCache.MiB)
            RequestVisible();
        UpdateWindowStatsText();
    }

    private IndexRange Range(double before = 0, double after = 0)
    {
        if (_itemSizes.Length == 0) return new(0, -1);
        int At(double pos) => GalleryLayoutCalculator.FindCenterIndex(_itemOffsets, _itemSizes, pos, 0);
        return new(At(Start - before * Screen), At(Start + (1 + after) * Screen));
    }

    // The canvas preserves the full scroll extent. Only nearby items get WPF containers.
    private void Realize()
    {
        if (_itemSizes.Length == 0) return;
        double length = _itemOffsets[^1] + _itemSizes[^1] + ItemSpacing;
        GalleryCanvas.Width = Vertical ? _primaryDimension : length;
        GalleryCanvas.Height = Vertical ? length : _primaryDimension;
        var range = Range(1, 1);
        Canvas.SetLeft(GalleryItemsControl, Vertical ? 0 : _itemOffsets[range.Start]);
        Canvas.SetTop(GalleryItemsControl, Vertical ? _itemOffsets[range.Start] : 0);
        while (_realized.Count > 0 && !range.Contains(_realized[0].Index)) _realized.RemoveAt(0);
        while (_realized.Count > 0 && !range.Contains(_realized[^1].Index)) _realized.RemoveAt(_realized.Count - 1);
        while (_realized.Count > 0 && _realized[0].Index > range.Start)
            _realized.Insert(0, _galleryItems[_realized[0].Index - 1]);
        for (int i = range.Start + _realized.Count; i <= range.End; i++) _realized.Add(_galleryItems[i]);
    }

    private void RequestVisible()
    {
        if (_isScrubbingSlider || _closing.IsCancellationRequested || _galleryItems.Count == 0) return;
        _requested = Range();
        _scheduler.RequestCenter(_currentCenterIndex, immediate: true);
    }

    private void TrackScroll(ScrollChangedEventArgs e)
    {
        Realize();
        double change = Vertical ? e.VerticalChange : e.HorizontalChange;
        bool wasFast = _fast;
        int previous = _direction;
        if (change != 0 && (Vertical ? e.ExtentHeightChange : e.ExtentWidthChange) == 0)
        {
            long now = Environment.TickCount64;
            long elapsed = Math.Clamp(now - _lastScroll, 16, 300);
            _lastScroll = now;
            _direction = Math.Sign(change);
            _fast = Math.Abs(change) >= Screen * 0.75 || Math.Abs(change) * 1000 > Screen * elapsed * 3;
            _settle.Stop();
            if (_fast) _settle.Start();
        }
        if (_requested != Range() || wasFast != _fast || previous != _direction)
            RequestVisible();
    }

    private async Task OnWindowSettledAsync(int centerIndex, CancellationToken ct)
    {
        // All requests are immediate on the dispatcher. Let pending scroll/layout changes settle first.
        await Dispatcher.Yield(DispatcherPriority.Loaded);
        if (ct.IsCancellationRequested || _galleryItems.Count == 0) return;
        Realize();
        var visible = _requested = Range();
        bool preview = _fast;
        var around = preview || _budget <= 256 * ReadingCache.MiB ? visible :
            Range(_direction switch { -1 => 8, 1 => 2, _ => 4 },
                  _direction switch { 1 => 8, -1 => 2, _ => 4 });
        var dpi = VisualTreeHelper.GetDpi(this);
        bool vertical = Vertical;
        int target = (int)Math.Ceiling(_primaryDimension * (vertical ? dpi.DpiScaleX : dpi.DpiScaleY));
        if (preview) target = Math.Min(target, 384);
        foreach (int i in ReadingCache.Plan(visible, around, centerIndex, _direction))
        {
            ct.ThrowIfCancellationRequested();
            var item = _galleryItems[i];
            if (item.IsLoadFailed) continue;
            if (visible.Contains(i)) _cache.Touch(i);
            else if (item.IsLoaded) continue; // Keep previews until the image actually enters the viewport.
            if (item.ImageSource is BitmapSource current &&
                (vertical ? current.PixelWidth : current.PixelHeight) >=
                Math.Min(target, vertical ? item.PixelWidth : item.PixelHeight)) continue;
            if (!visible.Contains(i) && _budget <= 256 * ReadingCache.MiB) break;
            await _decodeSemaphore.WaitAsync(ct);
            Decoded? result;
            try
            {
                long maxBytes = _budget / Math.Max(2, visible.Count + 1);
                result = await Task.Run(() => Decode(item, vertical, target, maxBytes), ct);
            }
            finally { _decodeSemaphore.Release(); }
            ct.ThrowIfCancellationRequested();
            if (result == null)
            {
                item.IsLoadFailed = !item.IsLoaded;
                continue;
            }
            var bmp = result.Bitmap;
            long bytes = (long)bmp.PixelWidth * bmp.PixelHeight * Math.Max(4, (bmp.Format.BitsPerPixel + 7) / 8);
            if (!_cache.Admit(i, bytes, _budget, Range(), Release))
            {
                if (visible.Contains(i) && !item.IsLoaded)
                {
                    if (bytes > _budget)
                    {
                        item.IsLoadFailed = true;
                        continue;
                    }
                    _cache.Trim(Math.Max(0, _budget - bytes), new IndexRange(0, -1), Release);
                    RequestVisible();
                    return;
                }
                continue;
            }
            item.ImageSource = bmp;
            item.PixelWidth = result.Width;
            item.PixelHeight = result.Height;
            if (!item.HasKnownAspectRatio)
            {
                item.AspectRatio = (double)result.Width / result.Height;
                item.HasKnownAspectRatio = true;
                ApplyDimensionsToItem(item);
                double size = vertical ? item.DisplayHeight : item.DisplayWidth;
                double delta = size - _itemSizes[i];
                _itemSizes[i] = size;
                for (int j = i + 1; j < _itemOffsets.Length; j++) _itemOffsets[j] += delta;
                Realize();
                if (i < visible.Start && Math.Abs(delta) > 0.5)
                {
                    if (vertical) GalleryScrollViewer.ScrollToVerticalOffset(GalleryScrollViewer.VerticalOffset + delta);
                    else GalleryScrollViewer.ScrollToHorizontalOffset(GalleryScrollViewer.HorizontalOffset + delta);
                }
            }
            UpdateUiState();
            if (Range() != visible)
            {
                RequestVisible();
                return;
            }
        }
    }

    private sealed record Decoded(BitmapSource Bitmap, int Width, int Height);

    private static Decoded? Decode(GalleryImageItem item, bool vertical, int target, long maxBytes)
    {
        try
        {
            // BitmapImage keeps StreamSource. BufferedStream drops its underlying ZIP buffer on disposal.
            using var stream = new BufferedStream(item.ArchiveSession is null
                ? File.Open(item.FilePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)
                : new MemoryStream(item.ArchiveSession.ReadEntryBytes(item.FilePath) ?? [], writable: false));
            var frame = BitmapFrame.Create(stream, BitmapCreateOptions.DelayCreation | BitmapCreateOptions.IgnoreColorProfile,
                BitmapCacheOption.None);
            int width = frame.PixelWidth, height = frame.PixelHeight;
            int primary = vertical ? width : height;
            double scale = Math.Sqrt(maxBytes / (8.0 * width * height));
            int pixels = Math.Max(1, (int)Math.Floor(Math.Min(target, primary * Math.Min(1, scale))));
            stream.Position = 0;
            var bmp = new BitmapImage();
            bmp.BeginInit();
            bmp.StreamSource = stream;
            bmp.CacheOption = BitmapCacheOption.OnLoad;
            bmp.CreateOptions = BitmapCreateOptions.IgnoreColorProfile;
            if (pixels < primary)
            {
                if (vertical) bmp.DecodePixelWidth = pixels;
                else bmp.DecodePixelHeight = pixels;
            }
            bmp.EndInit();
            bmp.Freeze();
            return new(bmp, width, height);
        }
        catch (Exception ex)
        {
            System.Diagnostics.Trace.TraceWarning(ex.Message);
            return null;
        }
    }
}
