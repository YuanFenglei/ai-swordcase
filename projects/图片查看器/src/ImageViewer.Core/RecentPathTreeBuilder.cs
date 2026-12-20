namespace ImageViewer.Core;

public sealed class RecentPathTreeNode
{
    public required string Label { get; init; }
    public required string FullPath { get; init; }
    public required bool IsOpenedFolder { get; init; }
    public bool HasAlias { get; init; }
    public required int OpenedCount { get; init; }
    public required IReadOnlyList<RecentPathTreeNode> Children { get; init; }
}

/// <summary>
/// Organizes already-opened directory paths into a compressed hierarchy split by path separators,
/// without scanning the filesystem or pulling in unopened root/sibling directories.
/// </summary>
public static class RecentPathTreeBuilder
{
    private sealed class MutableNode
    {
        public string Label { get; set; }
        public string FullPath { get; set; }
        public bool IsOpenedFolder { get; set; }
        public Dictionary<string, MutableNode> Children { get; } = new(StringComparer.OrdinalIgnoreCase);

        public MutableNode(string label, string fullPath)
        {
            Label = label;
            FullPath = fullPath;
        }
    }

    public static IReadOnlyList<RecentPathTreeNode> Build(
        IEnumerable<string> openedPaths,
        IReadOnlyDictionary<string, string>? aliases = null)
    {
        if (openedPaths is null)
            return [];

        var roots = new Dictionary<string, MutableNode>(StringComparer.OrdinalIgnoreCase);
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        foreach (string raw in openedPaths)
        {
            if (string.IsNullOrWhiteSpace(raw))
                continue;

            string normalized;
            try
            {
                normalized = RecentFolderStore.NormalizePath(raw);
            }
            catch
            {
                continue;
            }

            if (!seen.Add(normalized))
                continue;

            InsertPath(roots, normalized);
        }

        var result = new List<RecentPathTreeNode>(roots.Count);
        foreach (MutableNode root in roots.Values)
        {
            result.Add(CompressAndConvert(root, aliases));
        }

        result.Sort((a, b) => NaturalStringComparer.Instance.Compare(a.Label, b.Label));
        return result;
    }

    private static void InsertPath(Dictionary<string, MutableNode> roots, string normalizedPath)
    {
        string? root = Path.GetPathRoot(normalizedPath);
        if (string.IsNullOrEmpty(root))
        {
            var fallback = new MutableNode(normalizedPath, normalizedPath) { IsOpenedFolder = true };
            roots[normalizedPath] = fallback;
            return;
        }

        string rootKey = root.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        if (string.IsNullOrEmpty(rootKey))
            rootKey = root;

        if (!roots.TryGetValue(rootKey, out MutableNode? current))
        {
            current = new MutableNode(rootKey, root);
            roots[rootKey] = current;
        }

        string remainder = normalizedPath[root.Length..];
        string[] segments = remainder.Split(
            [Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar],
            StringSplitOptions.RemoveEmptyEntries);

        string runningPath = root;
        foreach (string segment in segments)
        {
            runningPath = Path.Combine(runningPath, segment);
            if (!current.Children.TryGetValue(segment, out MutableNode? child))
            {
                child = new MutableNode(segment, runningPath);
                current.Children[segment] = child;
            }
            current = child;
        }

        current.FullPath = normalizedPath;
        current.IsOpenedFolder = true;
    }

    private static RecentPathTreeNode CompressAndConvert(
        MutableNode node,
        IReadOnlyDictionary<string, string>? aliases)
    {
        var compressedChildren = new List<RecentPathTreeNode>(node.Children.Count);
        foreach (MutableNode child in node.Children.Values)
        {
            compressedChildren.Add(CompressAndConvert(child, aliases));
        }

        compressedChildren.Sort((a, b) => NaturalStringComparer.Instance.Compare(a.Label, b.Label));

        string label = node.Label;
        string fullPath = node.FullPath;
        bool isOpened = node.IsOpenedFolder;
        bool hasAlias = false;
        IReadOnlyList<RecentPathTreeNode> children = compressedChildren;

        // Compress unopened single-child ancestor chains (e.g. F:\ -> 图库 -> 漫画 -> 第1话)
        if (!isOpened && children.Count == 1)
        {
            RecentPathTreeNode onlyChild = children[0];
            if (onlyChild.HasAlias)
            {
                label = onlyChild.Label;
                hasAlias = true;
            }
            else
            {
                string prefix = label.EndsWith(':') || !label.EndsWith('\\')
                    ? label + "\\"
                    : label;
                label = prefix + onlyChild.Label;
            }

            fullPath = onlyChild.FullPath;
            isOpened = onlyChild.IsOpenedFolder;
            children = onlyChild.Children;
        }
        else if (label.Length == 2 && label[1] == ':')
        {
            // Display standalone drive root clearly as "F:\"
            label += "\\";
        }

        if (!hasAlias &&
            aliases is not null &&
            aliases.TryGetValue(fullPath, out string? alias) &&
            !string.IsNullOrWhiteSpace(alias))
        {
            label = alias.Trim();
            hasAlias = true;
        }

        int openedCount = (isOpened ? 1 : 0) + children.Sum(c => c.OpenedCount);
        return new RecentPathTreeNode
        {
            Label = label,
            FullPath = fullPath,
            IsOpenedFolder = isOpened,
            HasAlias = hasAlias,
            OpenedCount = openedCount,
            Children = children
        };
    }
}
