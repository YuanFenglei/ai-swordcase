using System.Text.Encodings.Web;
using System.Text.Json;

namespace ImageViewer.Core;

/// <summary>
/// Persists display aliases for directory paths in a separate JSON dictionary file
/// without modifying actual folder names on disk or mixing metadata into recent_folders.json.
/// </summary>
public sealed class FolderAliasStore
{
    private static readonly JsonSerializerOptions SerializerOptions = new()
    {
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    };

    private readonly string _storageFilePath;

    public FolderAliasStore(string storageFilePath)
    {
        if (string.IsNullOrWhiteSpace(storageFilePath))
            throw new ArgumentException("Storage file path cannot be empty.", nameof(storageFilePath));

        _storageFilePath = storageFilePath;
    }

    public static string GetDefaultStoragePath() =>
        Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ImageViewer",
            "folder_aliases.json");

    public Dictionary<string, string> Load()
    {
        var result = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        if (!File.Exists(_storageFilePath))
            return result;

        try
        {
            string json = File.ReadAllText(_storageFilePath);
            var raw = JsonSerializer.Deserialize<Dictionary<string, string>>(json);
            if (raw is null)
                return result;

            foreach (var (key, value) in raw)
            {
                if (string.IsNullOrWhiteSpace(key) || string.IsNullOrWhiteSpace(value))
                    continue;

                try
                {
                    string normalized = RecentFolderStore.NormalizePath(key);
                    result[normalized] = value.Trim();
                }
                catch
                {
                    // Skip invalid key
                }
            }
        }
        catch
        {
            return new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        }

        return result;
    }

    public Dictionary<string, string> SetAlias(string directoryPath, string? alias)
    {
        var map = Load();
        if (string.IsNullOrWhiteSpace(directoryPath))
            return map;

        string normalized = RecentFolderStore.NormalizePath(directoryPath);
        if (string.IsNullOrWhiteSpace(alias))
            map.Remove(normalized);
        else
            map[normalized] = alias.Trim();

        Save(map);
        return map;
    }

    public Dictionary<string, string> RemoveAlias(string directoryPath)
    {
        var map = Load();
        if (string.IsNullOrWhiteSpace(directoryPath))
            return map;

        string normalized = RecentFolderStore.NormalizePath(directoryPath);
        if (map.Remove(normalized))
            Save(map);

        return map;
    }

    public Dictionary<string, string> Clear()
    {
        var empty = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        Save(empty);
        return empty;
    }

    public Dictionary<string, string> PruneMissing(Func<string, bool>? existsPredicate = null)
    {
        var map = Load();
        if (map.Count == 0)
            return map;

        Func<string, bool> checkExists = existsPredicate ?? RecentFolderStore.DefaultPathExists;
        var keysToRemove = new List<string>();

        foreach (string key in map.Keys)
        {
            bool exists;
            try
            {
                exists = checkExists(key);
            }
            catch
            {
                exists = false;
            }

            if (!exists)
                keysToRemove.Add(key);
        }

        if (keysToRemove.Count > 0)
        {
            foreach (string key in keysToRemove)
            {
                map.Remove(key);
            }
            Save(map);
        }

        return map;
    }

    private void Save(Dictionary<string, string> map)
    {
        string? dir = Path.GetDirectoryName(_storageFilePath);
        if (!string.IsNullOrEmpty(dir))
            Directory.CreateDirectory(dir);

        string json = JsonSerializer.Serialize(map, SerializerOptions);
        string tempPath = _storageFilePath + ".tmp";
        File.WriteAllText(tempPath, json);
        File.Move(tempPath, _storageFilePath, overwrite: true);
    }
}
