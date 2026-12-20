using System.Globalization;

namespace ImageViewer.Core;

/// <summary>
/// Compares strings in natural order so embedded numbers sort numerically (e.g. 2 before 10).
/// </summary>
public sealed class NaturalStringComparer : IComparer<string>
{
    public static NaturalStringComparer Instance { get; } = new();

    public int Compare(string? x, string? y)
    {
        if (ReferenceEquals(x, y)) return 0;
        if (x is null) return -1;
        if (y is null) return 1;

        int ix = 0, iy = 0;
        while (ix < x.Length && iy < y.Length)
        {
            bool xDigit = char.IsDigit(x[ix]);
            bool yDigit = char.IsDigit(y[iy]);

            if (xDigit && yDigit)
            {
                int startX = ix;
                while (ix < x.Length && char.IsDigit(x[ix])) ix++;
                int startY = iy;
                while (iy < y.Length && char.IsDigit(y[iy])) iy++;

                ReadOnlySpan<char> numX = x.AsSpan(startX, ix - startX).TrimStart('0');
                ReadOnlySpan<char> numY = y.AsSpan(startY, iy - startY).TrimStart('0');

                if (numX.Length != numY.Length)
                    return numX.Length.CompareTo(numY.Length);

                int digitCmp = numX.SequenceCompareTo(numY);
                if (digitCmp != 0)
                    return digitCmp;

                int rawLenCmp = (ix - startX).CompareTo(iy - startY);
                if (rawLenCmp != 0)
                    return rawLenCmp;
            }
            else
            {
                int cmp = string.Compare(
                    x.Substring(ix, 1),
                    y.Substring(iy, 1),
                    CultureInfo.CurrentCulture,
                    CompareOptions.IgnoreCase);
                if (cmp != 0)
                    return cmp;
                ix++;
                iy++;
            }
        }

        return x.Length.CompareTo(y.Length);
    }
}
