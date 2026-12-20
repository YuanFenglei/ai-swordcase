using System.IO.Compression;

namespace ImageViewer.Core;

public sealed record ArchiveImageEntry(
    string EntryFullName,
    string DisplayName,
    long CompressedLength,
    long Length);

public sealed record ZipOpenResult(
    bool Success,
    ZipImageSession? Session,
    string? ErrorMessage);

/// <summary>
/// Read-only ZIP/CBZ archive session with zero disk extraction.
/// Archives <= 256 MB are loaded once into memory to eliminate repeated disk I/O and file locks;
/// larger archives use a shared read-only FileStream.
/// </summary>
public sealed class ZipImageSession : IDisposable
{
    public const long InMemoryThresholdBytes = 256L * 1024 * 1024;

    public static readonly HashSet<string> SupportedArchiveExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".zip", ".cbz"
    };

    private readonly object _readGate = new();
    private Stream? _backingStream;
    private ZipArchive? _archive;
    private bool _disposed;

    public string ArchivePath { get; }
    public bool IsInMemory { get; }
    public long ArchiveSizeBytes { get; }
    public IReadOnlyList<ArchiveImageEntry> Entries { get; }

    private ZipImageSession(
        string archivePath,
        bool isInMemory,
        long archiveSizeBytes,
        Stream backingStream,
        ZipArchive archive,
        IReadOnlyList<ArchiveImageEntry> entries)
    {
        ArchivePath = archivePath;
        IsInMemory = isInMemory;
        ArchiveSizeBytes = archiveSizeBytes;
        _backingStream = backingStream;
        _archive = archive;
        Entries = entries;
    }

    public static bool IsSupportedArchive(string? path)
    {
        if (string.IsNullOrWhiteSpace(path))
            return false;

        return SupportedArchiveExtensions.Contains(Path.GetExtension(path));
    }

    public static ZipOpenResult Open(string archivePath, long inMemoryThresholdBytes = InMemoryThresholdBytes)
    {
        if (string.IsNullOrWhiteSpace(archivePath) || !File.Exists(archivePath))
            return new ZipOpenResult(false, null, "找不到压缩包文件。");

        string fullPath = Path.GetFullPath(archivePath);
        Stream? stream = null;
        ZipArchive? archive = null;

        try
        {
            long fileSize = new FileInfo(fullPath).Length;
            bool inMemory = fileSize <= inMemoryThresholdBytes;

            stream = inMemory
                ? new MemoryStream(File.ReadAllBytes(fullPath), writable: false)
                : new FileStream(fullPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);

            archive = new ZipArchive(stream, ZipArchiveMode.Read, leaveOpen: false);

            var entries = new List<ArchiveImageEntry>();
            foreach (ZipArchiveEntry entry in archive.Entries)
            {
                if (string.IsNullOrEmpty(entry.Name))
                    continue;

                if (entry.FullName.StartsWith("__MACOSX/", StringComparison.OrdinalIgnoreCase) ||
                    entry.FullName.StartsWith("__MACOSX\\", StringComparison.OrdinalIgnoreCase) ||
                    Path.GetFileName(entry.Name).StartsWith("._", StringComparison.Ordinal))
                    continue;

                if (!ImageFileScanner.IsSupportedImage(entry.FullName))
                    continue;

                entries.Add(new ArchiveImageEntry(
                    entry.FullName,
                    entry.FullName,
                    entry.CompressedLength,
                    entry.Length));
            }

            if (entries.Count == 0)
            {
                archive.Dispose();
                return new ZipOpenResult(false, null, "压缩包内未找到支持的图片文件。");
            }

            entries.Sort((a, b) => NaturalStringComparer.Instance.Compare(a.EntryFullName, b.EntryFullName));
            var session = new ZipImageSession(fullPath, inMemory, fileSize, stream, archive, entries);
            return new ZipOpenResult(true, session, null);
        }
        catch (InvalidDataException)
        {
            archive?.Dispose();
            stream?.Dispose();
            return new ZipOpenResult(false, null, "压缩包格式无效或已损坏（不支持加密、RAR 或 7z 格式）。");
        }
        catch (NotSupportedException)
        {
            archive?.Dispose();
            stream?.Dispose();
            return new ZipOpenResult(false, null, "压缩包使用了不支持的压缩或加密方式。");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            archive?.Dispose();
            stream?.Dispose();
            return new ZipOpenResult(false, null, $"无法读取压缩包：{ex.Message}");
        }
    }

    public byte[]? ReadEntryBytes(string entryFullName)
    {
        if (string.IsNullOrEmpty(entryFullName))
            return null;

        lock (_readGate)
        {
            if (_disposed || _archive is null)
                return null;

            try
            {
                ZipArchiveEntry? entry = _archive.GetEntry(entryFullName);
                if (entry is null)
                    return null;

                using Stream entryStream = entry.Open();
                int capacity = entry.Length is > 0 and <= 64 * 1024 * 1024 ? (int)entry.Length : 0;
                using var ms = capacity > 0 ? new MemoryStream(capacity) : new MemoryStream();
                entryStream.CopyTo(ms);
                return ms.ToArray();
            }
            catch
            {
                return null;
            }
        }
    }

    public void Dispose()
    {
        lock (_readGate)
        {
            if (_disposed)
                return;

            _disposed = true;
            _archive?.Dispose();
            _archive = null;
            _backingStream?.Dispose();
            _backingStream = null;
        }
    }
}
