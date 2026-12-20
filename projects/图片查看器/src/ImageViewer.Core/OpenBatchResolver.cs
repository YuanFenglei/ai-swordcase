namespace ImageViewer.Core;

public sealed record ResolvedGalleryEntry(
    string SourcePath,
    string FileName,
    ZipImageSession? ArchiveSession);

public sealed record OpenBatchResult(
    bool Success,
    IReadOnlyList<ResolvedGalleryEntry> Entries,
    int InitialIndex,
    string? ActiveTargetPath,
    IReadOnlyList<string> RecentPathsToRecord,
    ZipImageSession? ActiveZipSession,
    IReadOnlyList<string> SkippedWarnings,
    string? ErrorMessage);

/// <summary>
/// Resolves single or multiple selected targets (loose images, directories, and .zip/.cbz archives):
/// records all valid target paths into the sidebar list while opening ONLY the first valid target
/// in arrival order as the active gallery.
/// </summary>
public static class OpenBatchResolver
{
    private const string EmptyFailureMessage = "未找到支持的图片文件或 ZIP/CBZ 图包。";

    public static OpenBatchResult Resolve(
        IEnumerable<string> inputPaths,
        long inMemoryThresholdBytes = ZipImageSession.InMemoryThresholdBytes,
        CancellationToken cancellationToken = default)
    {
        var raw = inputPaths
            .Select(TryGetFullPath)
            .Where(p => p is not null)
            .Cast<string>()
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();

        if (raw.Count == 0)
            return Fail(EmptyFailureMessage);

        // 1. Collect all valid recordable paths across every selected/dropped target in arrival order
        var allRecentPaths = new List<string>();
        var recentSeen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        void AddRecent(string? p)
        {
            if (string.IsNullOrWhiteSpace(p)) return;
            string norm = RecentFolderStore.NormalizePath(p);
            if (recentSeen.Add(norm))
                allRecentPaths.Add(norm);
        }

        foreach (string path in raw)
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (ZipImageSession.IsSupportedArchive(path) && File.Exists(path))
            {
                AddRecent(path);
            }
            else if (File.Exists(path) && ImageFileScanner.IsSupportedImage(path))
            {
                AddRecent(Path.GetDirectoryName(path));
            }
            else if (Directory.Exists(path))
            {
                if (ImageFileScanner.EnumerateDirectoryImages(path).Count > 0)
                {
                    AddRecent(path);
                }
                else
                {
                    foreach (string zip in ImageFileScanner.EnumerateDirectoryArchives(path))
                        AddRecent(zip);
                }
            }
        }

        // 2. Open ONLY the first valid target in original input order
        var warnings = new List<string>();
        List<ResolvedGalleryEntry>? entries = null;
        int initialIndex = 0;
        string? activeTargetPath = null;
        ZipImageSession? activeZipSession = null;

        foreach (string path in raw)
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (ZipImageSession.IsSupportedArchive(path) && File.Exists(path))
            {
                ZipOpenResult openRes = ZipImageSession.Open(path, inMemoryThresholdBytes);
                if (openRes.Success && openRes.Session is not null)
                {
                    activeZipSession = openRes.Session;
                    activeTargetPath = RecentFolderStore.NormalizePath(path);
                    initialIndex = 0;
                    entries = openRes.Session.Entries
                        .Select(e => new ResolvedGalleryEntry(e.EntryFullName, e.DisplayName, openRes.Session))
                        .ToList();
                    break;
                }

                warnings.Add($"{Path.GetFileName(path)}: {openRes.ErrorMessage ?? "无法打开"}");
            }
            else if (File.Exists(path) && ImageFileScanner.IsSupportedImage(path))
            {
                ImageCollectionResult col = ImageFileScanner.CollectImages([path]);
                if (col.Files.Count > 0)
                {
                    string? parent = Path.GetDirectoryName(path);
                    activeTargetPath = parent is not null ? RecentFolderStore.NormalizePath(parent) : null;
                    initialIndex = Math.Max(0, col.InitialIndex);
                    entries = col.Files
                        .Select(f => new ResolvedGalleryEntry(f, Path.GetFileName(f), null))
                        .ToList();
                    break;
                }
            }
            else if (Directory.Exists(path))
            {
                List<string> dirImages = ImageFileScanner.EnumerateDirectoryImages(path);
                if (dirImages.Count > 0)
                {
                    activeTargetPath = RecentFolderStore.NormalizePath(path);
                    initialIndex = 0;
                    entries = dirImages
                        .Select(f => new ResolvedGalleryEntry(f, Path.GetFileName(f), null))
                        .ToList();
                    break;
                }

                List<string> archives = ImageFileScanner.EnumerateDirectoryArchives(path);
                foreach (string zip in archives)
                {
                    cancellationToken.ThrowIfCancellationRequested();
                    ZipOpenResult openRes = ZipImageSession.Open(zip, inMemoryThresholdBytes);
                    if (openRes.Success && openRes.Session is not null)
                    {
                        activeZipSession = openRes.Session;
                        activeTargetPath = RecentFolderStore.NormalizePath(zip);
                        initialIndex = 0;
                        entries = openRes.Session.Entries
                            .Select(e => new ResolvedGalleryEntry(e.EntryFullName, e.DisplayName, openRes.Session))
                            .ToList();
                        break;
                    }

                    warnings.Add($"{Path.GetFileName(zip)}: {openRes.ErrorMessage ?? "无法打开"}");
                }

                if (entries is not null)
                    break;
            }
        }

        if (entries is null || entries.Count == 0)
        {
            activeZipSession?.Dispose();
            return Fail(warnings.FirstOrDefault() ?? EmptyFailureMessage, warnings);
        }

        // 3. Place ActiveTargetPath at index 0 of RecentPathsToRecord followed by all other targets
        var orderedRecent = new List<string>(allRecentPaths.Count);
        var orderedSeen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (!string.IsNullOrWhiteSpace(activeTargetPath) && orderedSeen.Add(activeTargetPath))
            orderedRecent.Add(activeTargetPath);

        foreach (string p in allRecentPaths)
        {
            if (orderedSeen.Add(p))
                orderedRecent.Add(p);
        }

        return new OpenBatchResult(
            true,
            entries,
            initialIndex,
            activeTargetPath,
            orderedRecent,
            activeZipSession,
            warnings,
            null);
    }

    private static OpenBatchResult Fail(string message, IReadOnlyList<string>? warnings = null) =>
        new(false, [], -1, null, [], null, warnings ?? [], message);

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
