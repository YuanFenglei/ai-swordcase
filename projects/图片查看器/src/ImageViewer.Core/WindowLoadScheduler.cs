namespace ImageViewer.Core;

/// <summary>
/// Anti-thrashing scheduler that debounces rapid scroll/scrub updates, suspends loading
/// during active scrubbing, and cancels obsolete in-flight decode work.
/// </summary>
public sealed class WindowLoadScheduler : IDisposable, IAsyncDisposable
{
    private readonly object _gate = new();
    private readonly TimeSpan _debounceDelay;
    private readonly Func<int, CancellationToken, Task> _onSettled;

    private CancellationTokenSource? _activeCts;
    private readonly TaskCompletionSource _drained = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private int _inFlight;
    private bool _disposed;

    public bool IsScrubbing { get; private set; }

    public WindowLoadScheduler(TimeSpan debounceDelay, Func<int, CancellationToken, Task> onSettled)
    {
        if (debounceDelay < TimeSpan.Zero)
            throw new ArgumentOutOfRangeException(nameof(debounceDelay));

        _debounceDelay = debounceDelay;
        _onSettled = onSettled ?? throw new ArgumentNullException(nameof(onSettled));
    }

    public void BeginScrub()
    {
        lock (_gate)
        {
            if (_disposed) return;
            IsScrubbing = true;
            CancelActiveLocked();
        }
    }

    public void EndScrub(int finalCenterIndex)
    {
        lock (_gate)
        {
            if (_disposed) return;
            IsScrubbing = false;
        }
        RequestCenter(finalCenterIndex, immediate: true);
    }

    public void RequestCenter(int centerIndex, bool immediate = false)
    {
        CancellationTokenSource cts;
        lock (_gate)
        {
            if (_disposed) return;
            if (IsScrubbing && !immediate)
                return;

            CancelActiveLocked();
            cts = new CancellationTokenSource();
            _activeCts = cts;
            _inFlight++;
        }

        _ = ScheduleAsync(centerIndex, immediate, cts);
    }

    public void Reset()
    {
        lock (_gate)
        {
            IsScrubbing = false;
            CancelActiveLocked();
        }
    }

    private async Task ScheduleAsync(int centerIndex, bool immediate, CancellationTokenSource cts)
    {
        CancellationToken token = cts.Token;
        try
        {
            if (!immediate && _debounceDelay > TimeSpan.Zero)
            {
                await Task.Delay(_debounceDelay, token).ConfigureAwait(false);
            }

            if (token.IsCancellationRequested)
                return;

            await _onSettled(centerIndex, token).ConfigureAwait(false);
        }
        catch (OperationCanceledException)
        {
            // Expected when superseded by a newer scroll/scrub target
        }
        finally
        {
            lock (_gate)
            {
                if (_activeCts == cts)
                    _activeCts = null;
                cts.Dispose();
                _inFlight--;
                if (_disposed && _inFlight == 0)
                    _drained.TrySetResult();
            }
        }
    }

    private void CancelActiveLocked()
    {
        var active = _activeCts;
        _activeCts = null;
        active?.Cancel();
    }

    public void Dispose()
    {
        lock (_gate)
        {
            if (_disposed) return;
            _disposed = true;
            IsScrubbing = false;
            CancelActiveLocked();
            if (_inFlight == 0)
                _drained.TrySetResult();
        }
    }

    public ValueTask DisposeAsync()
    {
        Dispose();
        return new ValueTask(_drained.Task);
    }
}
