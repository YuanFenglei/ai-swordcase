using System.Text.Encodings.Web;
using System.Text.Json;

namespace ImageViewer.Core;

public sealed record PruneResult(
    IReadOnlyList<string> RemainingPaths,
    IReadOnlyList<string> RemovedPaths);

/// <summary>
/// Persists recently opened directory paths as a plain JSON array of path strings.
/// </summary>
public sealed class RecentFolderStore
{
    private static readonly JsonSerializerOptions SerializerOptions = new()
    {
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    };

    private readonly string _storageFilePath;
    private readonly int _maxItems;

    public RecentFolderStore(string storageFilePath, int maxItems = 200)
    {
        if (string.IsNullOrWhiteSpace(storageFilePath))
            throw new ArgumentException("Storage file path cannot be empty.", nameof(storageFilePath));
        if (maxItems < 1)
            throw new ArgumentOutOfRangeException(nameof(maxItems), "MaxItems must be >= 1.");

        _storageFilePath = storageFilePath;
        _maxItems = maxItems;
    }

    public static string GetDefaultStoragePath() =>
        Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ImageViewer",
            "recent_folders.json");

    public static string NormalizePath(string path)
    {
        string full = Path.GetFullPath(path.Trim());
        string? root = Path.GetPathRoot(full);
        if (!string.Equals(full, root, StringComparison.OrdinalIgnoreCase))
        {
            full = full.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        }
        return full;
    }

    public static bool DefaultPathExists(string path)
    {
        if (string.IsNullOrWhiteSpace(path))
            return false;

        try
        {
            return ZipImageSession.IsSupportedArchive(path)
                ? File.Exists(path)
                : Directory.Exists(path);
        }
        catch
        {
            return false;
        }
    }

    public IReadOnlyList<string> Load()
    {
        if (!File.Exists(_storageFilePath))
            return [];

        try
        {
            string json = File.ReadAllText(_storageFilePath);
            var raw = JsonSerializer.Deserialize<List<string>>(json);
            if (raw is null || raw.Count == 0)
                return [];

            var deduped = new List<string>();
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            foreach (string entry in raw)
            {
                if (string.IsNullOrWhiteSpace(entry))
                    continue;

                string normalized;
                try
                {
                    normalized = NormalizePath(entry);
                }
                catch
                {
                    continue;
                }

                if (seen.Add(normalized))
                {
                    deduped.Add(normalized);
                    if (deduped.Count >= _maxItems)
                        break;
                }
            }

            return deduped;
        }
        catch
        {
            return [];
        }
    }

    public IReadOnlyList<string> Record(string directoryPath)
    {
        if (string.IsNullOrWhiteSpace(directoryPath))
            return Load();

        string normalized = NormalizePath(directoryPath);
        var items = Load().ToList();
        items.RemoveAll(p => string.Equals(p, normalized, StringComparison.OrdinalIgnoreCase));
        items.Insert(0, normalized);

        if (items.Count > _maxItems)
            items.RemoveRange(_maxItems, items.Count - _maxItems);

        Save(items);
        return items;
    }

    public IReadOnlyList<string> RecordMany(IEnumerable<string> directoryPaths)
    {
        var incoming = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        foreach (string raw in directoryPaths)
        {
            if (string.IsNullOrWhiteSpace(raw))
                continue;

            string normalized;
            try
            {
                normalized = NormalizePath(raw);
            }
            catch
            {
                continue;
            }

            if (seen.Add(normalized))
                incoming.Add(normalized);
        }

        if (incoming.Count == 0)
            return Load();

        var items = new List<string>(incoming);
        foreach (string existing in Load())
        {
            if (seen.Add(existing))
                items.Add(existing);
        }

        if (items.Count > _maxItems)
            items.RemoveRange(_maxItems, items.Count - _maxItems);

        Save(items);
        return items;
    }

    public IReadOnlyList<string> Remove(string directoryPath)
    {
        if (string.IsNullOrWhiteSpace(directoryPath))
            return Load();

        string normalized = NormalizePath(directoryPath);
        var items = Load().ToList();
        items.RemoveAll(p => string.Equals(p, normalized, StringComparison.OrdinalIgnoreCase));
        Save(items);
        return items;
    }

    public IReadOnlyList<string> Clear()
    {
        var empty = Array.Empty<string>();
        Save(empty);
        return empty;
    }

    public PruneResult PruneMissing(Func<string, bool>? existsPredicate = null)
    {
        var loaded = Load();
        if (loaded.Count == 0)
            return new PruneResult(Array.Empty<string>(), Array.Empty<string>());

        Func<string, bool> checkExists = existsPredicate ?? DefaultPathExists;
        var remaining = new List<string>(loaded.Count);
        var removed = new List<string>();

        foreach (string path in loaded)
        {
            bool exists;
            try
            {
                exists = checkExists(path);
            }
            catch
            {
                exists = false;
            }

            if (exists)
                remaining.Add(path);
            else
                removed.Add(path);
        }

        if (removed.Count > 0)
            Save(remaining);

        return new PruneResult(remaining, removed);
    }

    private void Save(IReadOnlyList<string> paths)
    {
        string? dir = Path.GetDirectoryName(_storageFilePath);
        if (!string.IsNullOrEmpty(dir))
            Directory.CreateDirectory(dir);

        string json = JsonSerializer.Serialize(paths, SerializerOptions);
        string tempPath = _storageFilePath + ".tmp";
        File.WriteAllText(tempPath, json);
        File.Move(tempPath, _storageFilePath, overwrite: true);
    }
}
