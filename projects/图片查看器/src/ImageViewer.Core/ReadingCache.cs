namespace ImageViewer.Core;

/// <summary>UI-thread LRU. The gallery owns the actual bitmaps.</summary>
public sealed class ReadingCache
{
    public const long MiB = 1024 * 1024;
    public const long Ceiling = 4096 * MiB;
    private readonly LinkedList<int> _order = new();
    private readonly Dictionary<int, (LinkedListNode<int> Node, long Bytes)> _entries = [];
    public long Bytes { get; private set; }
    public int Count => _entries.Count;

    public static long Budget(long available, long cached)
        => Math.Clamp((available + cached - 3072 * MiB) / 2, 128 * MiB, Ceiling);

    public void Touch(int index)
    {
        if (!_entries.TryGetValue(index, out var entry)) return;
        _order.Remove(entry.Node);
        _order.AddLast(entry.Node);
    }

    private void Remove(int index)
    {
        if (!_entries.Remove(index, out var entry)) return;
        _order.Remove(entry.Node);
        Bytes -= entry.Bytes;
    }

    public void Clear()
    {
        _entries.Clear();
        _order.Clear();
        Bytes = 0;
    }

    public void Trim(long limit, IndexRange visible, Action<int> release)
    {
        TrimExcept(limit, visible, -1, release);
    }

    private void TrimExcept(long limit, IndexRange visible, int replacing, Action<int> release)
    {
        var node = _order.First;
        while (Bytes > limit && node != null)
        {
            int index = node.Value;
            node = node.Next;
            if (index == replacing || visible.Contains(index)) continue;
            Remove(index);
            release(index);
        }
    }

    public bool Admit(int index, long size, long limit, IndexRange visible, Action<int> release)
    {
        if (size <= 0 || size > limit) return false;
        long old = _entries.TryGetValue(index, out var previous) ? previous.Bytes : 0;
        TrimExcept(limit - size + old, visible, index, release);
        if (Bytes - old + size > limit) return false;
        Remove(index);
        _entries.Add(index, (_order.AddLast(index), size));
        Bytes += size;
        return true;
    }

    public static IEnumerable<int> Plan(IndexRange visible, IndexRange around, int center, int direction)
    {
        foreach (int i in Enumerable.Range(visible.Start, visible.Count).OrderBy(i => Math.Abs(i - center)))
            yield return i;
        for (int d = 1; visible.Start - d >= around.Start || visible.End + d <= around.End; d++)
        {
            if (direction < 0 && visible.Start - d >= around.Start) yield return visible.Start - d;
            if (visible.End + d <= around.End) yield return visible.End + d;
            if (direction >= 0 && visible.Start - d >= around.Start) yield return visible.Start - d;
        }
    }
}
