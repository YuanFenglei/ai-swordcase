namespace ImageViewer.Core;

/// <summary>
/// Pure helper defining per-extension Windows "Open With" and Default Apps ProgIDs and commands.
/// </summary>
public static class FileAssociationSpec
{
    public const string AppId = "WanjianImageViewer";
    public const string AppFriendlyName = "图片查看器";
    public const string AppDescription = "支持竖铺/横铺连续拼接与滑动窗口的本地图片查看器";
    public const string ExeRegistryName = "ImageViewer.exe";

    public static readonly string[] AllSupportedExtensions =
    [
        ".webp", ".png", ".jpg", ".jpeg", ".bmp", ".gif", ".tif", ".tiff", ".ico"
    ];

    public static string NormalizeExtension(string? ext)
    {
        if (string.IsNullOrWhiteSpace(ext))
            return string.Empty;

        string trimmed = ext.Trim().ToLowerInvariant();
        if (!trimmed.StartsWith('.'))
            trimmed = "." + trimmed;

        return ImageFileScanner.SupportedExtensions.Contains(trimmed) ? trimmed : string.Empty;
    }

    public static string GetProgId(string normalizedExt)
    {
        string ext = NormalizeExtension(normalizedExt);
        if (string.IsNullOrEmpty(ext))
            throw new ArgumentException($"Unsupported extension: {normalizedExt}", nameof(normalizedExt));

        return $"{AppId}.{ext.TrimStart('.')}";
    }

    public static string BuildOpenCommand(string exePath)
    {
        if (string.IsNullOrWhiteSpace(exePath))
            throw new ArgumentException("Executable path cannot be empty.", nameof(exePath));

        string fullPath = Path.GetFullPath(exePath.Trim());
        return $"\"{fullPath}\" \"%1\"";
    }

    public static IReadOnlyList<string> NormalizeExtensions(IEnumerable<string> extensions)
    {
        var result = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        foreach (string raw in extensions)
        {
            string norm = NormalizeExtension(raw);
            if (!string.IsNullOrEmpty(norm) && seen.Add(norm))
                result.Add(norm);
        }

        return result;
    }
}
