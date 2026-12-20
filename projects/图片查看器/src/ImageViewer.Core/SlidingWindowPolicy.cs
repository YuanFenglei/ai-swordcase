namespace ImageViewer.Core;

public enum LayoutOrientation
{
    Vertical = 0,
    Horizontal = 1
}

public readonly record struct IndexRange(int Start, int End)
{
    public bool IsEmpty => End < Start;
    public int Count => IsEmpty ? 0 : (End - Start + 1);
    public bool Contains(int index) => !IsEmpty && index >= Start && index <= End;
}

public sealed record WindowDiff(
    IndexRange LoadRange,
    IReadOnlyList<int> ToLoad,
    IReadOnlyList<int> ToUnload);

/// <summary>
/// Computes which image indices should be loaded or unloaded around a center index,
/// using a fixed sliding window and hysteresis margin to prevent thrashing.
/// </summary>
public sealed class SlidingWindowPolicy
{
    public int WindowSize { get; }
    public int HysteresisMargin { get; }
    public int MaxRetainedCount => WindowSize + HysteresisMargin;

    public SlidingWindowPolicy(int windowSize = 10, int hysteresisMargin = 2)
    {
        if (windowSize < 1)
            throw new ArgumentOutOfRangeException(nameof(windowSize), "WindowSize must be >= 1.");
        if (hysteresisMargin < 0)
            throw new ArgumentOutOfRangeException(nameof(hysteresisMargin), "HysteresisMargin must be >= 0.");

        WindowSize = windowSize;
        HysteresisMargin = hysteresisMargin;
    }

    public IndexRange ComputeLoadRange(int centerIndex, int totalCount)
    {
        if (totalCount <= 0)
            return new IndexRange(0, -1);

        int clampedCenter = Math.Clamp(centerIndex, 0, totalCount - 1);
        if (totalCount <= WindowSize)
            return new IndexRange(0, totalCount - 1);

        int before = (WindowSize - 1) / 2;
        int start = Math.Clamp(clampedCenter - before, 0, totalCount - WindowSize);
        int end = start + WindowSize - 1;
        return new IndexRange(start, end);
    }

    public WindowDiff ComputeDiff(int centerIndex, int totalCount, IReadOnlySet<int> currentlyLoaded)
    {
        IndexRange loadRange = ComputeLoadRange(centerIndex, totalCount);
        if (loadRange.IsEmpty)
        {
            return new WindowDiff(loadRange, [], currentlyLoaded.OrderBy(i => i).ToList());
        }

        int clampedCenter = Math.Clamp(centerIndex, 0, totalCount - 1);

        var toLoad = new List<int>();
        for (int i = loadRange.Start; i <= loadRange.End; i++)
        {
            if (!currentlyLoaded.Contains(i))
                toLoad.Add(i);
        }

        // Load closest images to the viewport center first
        toLoad.Sort((a, b) =>
        {
            int distCmp = Math.Abs(a - clampedCenter).CompareTo(Math.Abs(b - clampedCenter));
            return distCmp != 0 ? distCmp : a.CompareTo(b);
        });

        int retainStart = Math.Max(0, loadRange.Start - HysteresisMargin);
        int retainEnd = Math.Min(totalCount - 1, loadRange.End + HysteresisMargin);

        var toUnload = new List<int>();
        var remainingOutsideWindow = new List<int>();
        int remainingCount = 0;

        foreach (int idx in currentlyLoaded)
        {
            if (idx < retainStart || idx > retainEnd)
            {
                toUnload.Add(idx);
            }
            else
            {
                remainingCount++;
                if (!loadRange.Contains(idx))
                    remainingOutsideWindow.Add(idx);
            }
        }

        // Enforce MaxRetainedCount cap by evicting farthest hysteresis items first
        int excess = remainingCount + toLoad.Count - MaxRetainedCount;
        if (excess > 0 && remainingOutsideWindow.Count > 0)
        {
            remainingOutsideWindow.Sort((a, b) =>
            {
                int distCmp = Math.Abs(b - clampedCenter).CompareTo(Math.Abs(a - clampedCenter));
                return distCmp != 0 ? distCmp : b.CompareTo(a);
            });

            int evictCount = Math.Min(excess, remainingOutsideWindow.Count);
            for (int i = 0; i < evictCount; i++)
            {
                toUnload.Add(remainingOutsideWindow[i]);
            }
        }

        toUnload.Sort();
        return new WindowDiff(loadRange, toLoad, toUnload);
    }
}
