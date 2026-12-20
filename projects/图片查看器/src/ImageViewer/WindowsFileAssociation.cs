using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using ImageViewer.Core;
using Microsoft.Win32;

namespace ImageViewer;

public sealed record AssociationResult(
    bool Success,
    IReadOnlyList<string> Extensions,
    string? CurrentUserChoiceProgId,
    string Message);

/// <summary>
/// Registers per-extension Windows "Open With" and Default Apps entries under HKCU (no admin required).
/// Never modifies or spoofs Windows protected UserChoice hashes.
/// </summary>
public static class WindowsFileAssociation
{
    private const int ShcneAssocChanged = 0x08000000;
    private const uint ShcnfIdList = 0x0000;

    [DllImport("shell32.dll")]
    private static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

    public static string GetExecutablePath()
    {
        string? processPath = Environment.ProcessPath;
        if (!string.IsNullOrWhiteSpace(processPath) && File.Exists(processPath))
            return processPath;

        return Path.Combine(AppContext.BaseDirectory, FileAssociationSpec.ExeRegistryName);
    }

    public static string? GetUserChoiceProgId(string ext)
    {
        string normalized = FileAssociationSpec.NormalizeExtension(ext);
        if (string.IsNullOrEmpty(normalized))
            return null;

        try
        {
            using RegistryKey? key = Registry.CurrentUser.OpenSubKey(
                $@"Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\{normalized}\UserChoice");
            return key?.GetValue("ProgId") as string;
        }
        catch
        {
            return null;
        }
    }

    public static IReadOnlySet<string> GetRegisteredExtensions()
    {
        var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        try
        {
            using RegistryKey? key = Registry.CurrentUser.OpenSubKey(
                $@"Software\{FileAssociationSpec.AppId}\Capabilities\FileAssociations");
            if (key is null) return set;

            foreach (string name in key.GetValueNames())
            {
                string norm = FileAssociationSpec.NormalizeExtension(name);
                if (!string.IsNullOrEmpty(norm))
                    set.Add(norm);
            }
        }
        catch
        {
            // Ignore read errors
        }
        return set;
    }

    public static AssociationResult Register(string exePath, IEnumerable<string> extensions)
    {
        IReadOnlyList<string> normalized = FileAssociationSpec.NormalizeExtensions(extensions);
        if (normalized.Count == 0)
        {
            return new AssociationResult(false, [], null, "未选择任何有效图片格式。");
        }

        string fullExe = Path.GetFullPath(exePath);
        if (!File.Exists(fullExe))
        {
            return new AssociationResult(false, [], null, $"找不到可执行文件：{fullExe}");
        }

        string command = FileAssociationSpec.BuildOpenCommand(fullExe);

        try
        {
            // 1. Register Applications\ImageViewer.exe
            string appBaseKey = $@"Software\Classes\Applications\{FileAssociationSpec.ExeRegistryName}";
            using (RegistryKey appKey = Registry.CurrentUser.CreateSubKey(appBaseKey))
            {
                appKey.SetValue("FriendlyAppName", FileAssociationSpec.AppFriendlyName);
            }
            using (RegistryKey shellOpenKey = Registry.CurrentUser.CreateSubKey($@"{appBaseKey}\shell\open"))
            {
                shellOpenKey.SetValue("FriendlyAppName", $"使用 {FileAssociationSpec.AppFriendlyName} 打开");
            }
            using (RegistryKey cmdKey = Registry.CurrentUser.CreateSubKey($@"{appBaseKey}\shell\open\command"))
            {
                cmdKey.SetValue(string.Empty, command);
            }

            Registry.CurrentUser.DeleteSubKeyTree($@"{appBaseKey}\SupportedTypes", throwOnMissingSubKey: false);
            using (RegistryKey supportedKey = Registry.CurrentUser.CreateSubKey($@"{appBaseKey}\SupportedTypes"))
            {
                foreach (string ext in normalized)
                    supportedKey.SetValue(ext, string.Empty);
            }

            // 2. Register Default Apps Capabilities + RegisteredApplications
            string capKeyPath = $@"Software\{FileAssociationSpec.AppId}\Capabilities";
            using (RegistryKey capKey = Registry.CurrentUser.CreateSubKey(capKeyPath))
            {
                capKey.SetValue("ApplicationName", FileAssociationSpec.AppFriendlyName);
                capKey.SetValue("ApplicationDescription", FileAssociationSpec.AppDescription);
            }

            Registry.CurrentUser.DeleteSubKeyTree($@"{capKeyPath}\FileAssociations", throwOnMissingSubKey: false);
            using (RegistryKey assocKey = Registry.CurrentUser.CreateSubKey($@"{capKeyPath}\FileAssociations"))
            {
                foreach (string ext in normalized)
                    assocKey.SetValue(ext, FileAssociationSpec.GetProgId(ext));
            }

            using (RegistryKey regAppsKey = Registry.CurrentUser.CreateSubKey(@"Software\RegisteredApplications"))
            {
                regAppsKey.SetValue(FileAssociationSpec.AppId, capKeyPath);
            }

            // 3. Register per-extension ProgId and OpenWithProgids (cleanup unchecked extensions first)
            var selectedSet = new HashSet<string>(normalized, StringComparer.OrdinalIgnoreCase);
            foreach (string ext in FileAssociationSpec.AllSupportedExtensions)
            {
                string progId = FileAssociationSpec.GetProgId(ext);
                if (!selectedSet.Contains(ext))
                {
                    CleanupSingleExtension(ext, progId);
                    continue;
                }

                using (RegistryKey progKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{progId}"))
                {
                    progKey.SetValue(string.Empty, $"{ext.TrimStart('.').ToUpperInvariant()} 图片（{FileAssociationSpec.AppFriendlyName}）");
                }
                using (RegistryKey iconKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{progId}\DefaultIcon"))
                {
                    iconKey.SetValue(string.Empty, $"\"{fullExe}\",0");
                }
                using (RegistryKey progCmdKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{progId}\shell\open\command"))
                {
                    progCmdKey.SetValue(string.Empty, command);
                }
                using (RegistryKey openWithKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{ext}\OpenWithProgids"))
                {
                    openWithKey.SetValue(progId, Array.Empty<byte>(), RegistryValueKind.None);
                }
                using (RegistryKey explorerOpenWithKey = Registry.CurrentUser.CreateSubKey(
                    $@"Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\{ext}\OpenWithProgids"))
                {
                    explorerOpenWithKey.SetValue(progId, Array.Empty<byte>(), RegistryValueKind.None);
                }
                using (RegistryKey extKey = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{ext}"))
                {
                    string? currentDefault = extKey.GetValue(string.Empty) as string;
                    if (string.IsNullOrWhiteSpace(currentDefault))
                        extKey.SetValue(string.Empty, progId);
                }
            }

            SHChangeNotify(ShcneAssocChanged, ShcnfIdList, IntPtr.Zero, IntPtr.Zero);

            string checkExt = selectedSet.Contains(".webp") ? ".webp" : normalized[0];
            string? userChoice = GetUserChoiceProgId(checkExt);
            string expectedProgId = FileAssociationSpec.GetProgId(checkExt);
            string extListText = string.Join(", ", normalized);

            string msg = string.IsNullOrWhiteSpace(userChoice) ||
                         string.Equals(userChoice, expectedProgId, StringComparison.OrdinalIgnoreCase)
                ? $"已成功为 {extListText} 注册“{FileAssociationSpec.AppFriendlyName}”打开方式。"
                : $"已成功注册 {extListText} 的“打开方式”与“默认应用”条目。\n\n检测到系统当前 {checkExt} 默认应用为：{userChoice}。\n请在右键“打开方式 -> 选择其他应用 -> 图片查看器 -> 始终”，或在“系统默认应用设置”中选定一次即可双击默认启动。";

            return new AssociationResult(true, normalized, userChoice, msg);
        }
        catch (Exception ex)
        {
            return new AssociationResult(false, [], null, $"写入注册表失败：{ex.Message}");
        }
    }

    public static void UnregisterAll()
    {
        using (RegistryKey? regAppsKey = Registry.CurrentUser.OpenSubKey(@"Software\RegisteredApplications", writable: true))
        {
            regAppsKey?.DeleteValue(FileAssociationSpec.AppId, throwOnMissingValue: false);
        }

        Registry.CurrentUser.DeleteSubKeyTree($@"Software\{FileAssociationSpec.AppId}", throwOnMissingSubKey: false);
        Registry.CurrentUser.DeleteSubKeyTree($@"Software\Classes\Applications\{FileAssociationSpec.ExeRegistryName}", throwOnMissingSubKey: false);

        foreach (string ext in FileAssociationSpec.AllSupportedExtensions)
        {
            CleanupSingleExtension(ext, FileAssociationSpec.GetProgId(ext));
        }

        SHChangeNotify(ShcneAssocChanged, ShcnfIdList, IntPtr.Zero, IntPtr.Zero);
    }

    public static void OpenWindowsDefaultAppsSettings()
    {
        Process.Start(new ProcessStartInfo("ms-settings:defaultapps") { UseShellExecute = true });
    }

    private static void CleanupSingleExtension(string ext, string progId)
    {
        Registry.CurrentUser.DeleteSubKeyTree($@"Software\Classes\{progId}", throwOnMissingSubKey: false);

        using (RegistryKey? openWithKey = Registry.CurrentUser.OpenSubKey($@"Software\Classes\{ext}\OpenWithProgids", writable: true))
        {
            openWithKey?.DeleteValue(progId, throwOnMissingValue: false);
        }

        using (RegistryKey? explorerOpenWithKey = Registry.CurrentUser.OpenSubKey(
            $@"Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\{ext}\OpenWithProgids", writable: true))
        {
            explorerOpenWithKey?.DeleteValue(progId, throwOnMissingValue: false);
        }

        using (RegistryKey? extKey = Registry.CurrentUser.OpenSubKey($@"Software\Classes\{ext}", writable: true))
        {
            if (extKey?.GetValue(string.Empty) is string current &&
                string.Equals(current, progId, StringComparison.OrdinalIgnoreCase))
            {
                extKey.SetValue(string.Empty, string.Empty);
            }
        }
    }
}
