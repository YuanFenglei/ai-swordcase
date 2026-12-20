namespace ImageViewer.Core;

public sealed record ImageCollectionResult(IReadOnlyList<string> Files, int InitialIndex);

/// <summary>
/// Discovers and sorts supported image files from dropped or opened paths.
/// </summary>
public static class ImageFileScanner
{
    public static readonly HashSet<string> SupportedExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".png", ".jpg", ".jpeg", ".bmp", ".gif", ".webp", ".tif", ".tiff", ".ico"
    };

    public static bool IsSupportedImage(string? path)
    {
        if (string.IsNullOrWhiteSpace(path)) return false;
        string ext = Path.GetExtension(path);
        return SupportedExtensions.Contains(ext);
    }

    /// <summary>
    /// Collects images from a mix of file/directory paths.
    /// - Single image file: scans its parent directory and selects that file.
    /// - Single directory: scans top-level supported images in that directory.
    /// - Multiple paths: collects supported images (and top-level images of any directories), sorted naturally.
    /// </summary>
    public static ImageCollectionResult CollectImages(IEnumerable<string> inputPaths)
    {
        var raw = inputPaths
            .Select(TryGetFullPath)
            .Where(p => p is not null)
            .Cast<string>()
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();

        if (raw.Count == 0)
            return new ImageCollectionResult([], -1);

        if (raw.Count == 1)
        {
            string single = raw[0];
            if (Directory.Exists(single))
            {
                var dirImages = EnumerateDirectoryImages(single);
                return new ImageCollectionResult(dirImages, dirImages.Count > 0 ? 0 : -1);
            }

            if (File.Exists(single) && IsSupportedImage(single))
            {
                string? parent = Path.GetDirectoryName(single);
                var siblings = parent is not null ? EnumerateDirectoryImages(parent) : [single];
                int idx = siblings.FindIndex(f => string.Equals(f, single, StringComparison.OrdinalIgnoreCase));
                if (idx < 0)
                {
                    siblings = [single];
                    idx = 0;
                }
                return new ImageCollectionResult(siblings, idx);
            }

            return new ImageCollectionResult([], -1);
        }

        var collected = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (string path in raw)
        {
            if (Directory.Exists(path))
            {
                foreach (string img in EnumerateDirectoryImages(path))
                    collected.Add(img);
            }
            else if (File.Exists(path) && IsSupportedImage(path))
            {
                collected.Add(path);
            }
        }

        var sorted = collected.ToList();
        sorted.Sort((a, b) => NaturalStringComparer.Instance.Compare(Path.GetFileName(a), Path.GetFileName(b)));
        return new ImageCollectionResult(sorted, sorted.Count > 0 ? 0 : -1);
    }

    public static List<string> EnumerateDirectoryImages(string directoryPath) =>
        EnumerateDirectoryFiltered(directoryPath, IsSupportedImage);

    public static List<string> EnumerateDirectoryArchives(string directoryPath) =>
        EnumerateDirectoryFiltered(directoryPath, ZipImageSession.IsSupportedArchive);

    private static List<string> EnumerateDirectoryFiltered(string directoryPath, Func<string, bool> predicate)
    {
        if (string.IsNullOrWhiteSpace(directoryPath) || !Directory.Exists(directoryPath))
            return [];

        try
        {
            var files = Directory.EnumerateFiles(directoryPath, "*.*", SearchOption.TopDirectoryOnly)
                .Where(predicate)
                .ToList();

            files.Sort((a, b) => NaturalStringComparer.Instance.Compare(Path.GetFileName(a), Path.GetFileName(b)));
            return files;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException)
        {
            return [];
        }
    }

    private static string? TryGetFullPath(string? path)
    {
        if (string.IsNullOrWhiteSpace(path))
            return null;

        try
        {
            return Path.GetFullPath(path.Trim());
        }
        catch
        {
            return null;
        }
    }
}
