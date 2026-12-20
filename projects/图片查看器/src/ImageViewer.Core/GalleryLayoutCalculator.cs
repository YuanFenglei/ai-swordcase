namespace ImageViewer.Core;

/// <summary>
/// Computes cumulative layout offsets and performs O(log N) center-index lookup for tiled images.
/// </summary>
public static class GalleryLayoutCalculator
{
    public static double[] ComputeOffsets(IReadOnlyList<double> itemSizes, double spacing)
    {
        if (itemSizes.Count == 0)
            return [];

        var offsets = new double[itemSizes.Count];
        offsets[0] = 0;
        for (int i = 1; i < itemSizes.Count; i++)
        {
            offsets[i] = offsets[i - 1] + itemSizes[i - 1] + spacing;
        }
        return offsets;
    }

    public static int FindCenterIndex(
        IReadOnlyList<double> offsets,
        IReadOnlyList<double> itemSizes,
        double viewportStart,
        double viewportExtent)
    {
        int count = offsets.Count;
        if (count == 0 || itemSizes.Count != count)
            return -1;

        double target = viewportStart + Math.Max(0, viewportExtent) * 0.5;
        if (target <= offsets[0])
            return 0;

        int lo = 0;
        int hi = count - 1;
        while (lo <= hi)
        {
            int mid = lo + (hi - lo) / 2;
            double start = offsets[mid];
            double end = start + itemSizes[mid];

            if (target < start)
            {
                hi = mid - 1;
            }
            else if (target > end)
            {
                lo = mid + 1;
            }
            else
            {
                return mid;
            }
        }

        // target landed in spacing gap between items; pick the closer boundary item
        return Math.Clamp(hi, 0, count - 1);
    }
}
