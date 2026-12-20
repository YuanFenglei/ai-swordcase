using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ImageViewer.Core;

namespace ImageViewer;

public partial class FileAssociationWindow : Window
{
    private readonly List<CheckBox> _checkBoxes = [];

    public FileAssociationWindow()
    {
        InitializeComponent();
        BuildCheckBoxes();
        RefreshStatusText();
    }

    private void BuildCheckBoxes()
    {
        IReadOnlySet<string> registered = WindowsFileAssociation.GetRegisteredExtensions();
        bool hasAny = registered.Count > 0;

        foreach (string ext in FileAssociationSpec.AllSupportedExtensions)
        {
            var cb = new CheckBox
            {
                Content = ext,
                Tag = ext,
                IsChecked = hasAny ? registered.Contains(ext) : string.Equals(ext, ".webp", StringComparison.OrdinalIgnoreCase),
                Foreground = new SolidColorBrush(Color.FromRgb(230, 237, 243)),
                FontSize = 13,
                Margin = new Thickness(0, 4, 18, 4),
                MinWidth = 76,
                Cursor = System.Windows.Input.Cursors.Hand
            };
            _checkBoxes.Add(cb);
            ExtensionCheckPanel.Children.Add(cb);
        }
    }

    private void RefreshStatusText(string? customNotice = null)
    {
        string? webpChoice = WindowsFileAssociation.GetUserChoiceProgId(".webp");
        string expectedWebp = FileAssociationSpec.GetProgId(".webp");

        string choiceLine = string.IsNullOrWhiteSpace(webpChoice)
            ? "当前 .webp 系统默认：未锁定（注册后双击即可生效）"
            : string.Equals(webpChoice, expectedWebp, StringComparison.OrdinalIgnoreCase)
                ? "当前 .webp 系统默认：已是本应用（双击即可直接打开）"
                : $"当前 .webp 系统默认：{webpChoice}\n提示：Windows 保护默认应用选择，注册后在右键“打开方式 -> 选择其他应用 -> 图片查看器 -> 始终”或系统默认应用里选一次即可。";

        TxtStatus.Text = string.IsNullOrWhiteSpace(customNotice)
            ? choiceLine
            : $"{customNotice}\n\n{choiceLine}";
    }

    private void Register_Click(object sender, RoutedEventArgs e)
    {
        var selected = _checkBoxes
            .Where(cb => cb.IsChecked == true && cb.Tag is string)
            .Select(cb => (string)cb.Tag)
            .ToList();

        if (selected.Count == 0)
        {
            MessageBox.Show(this, "请至少勾选一个图片格式（建议至少勾选 .webp）。", "提示", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        string exePath = WindowsFileAssociation.GetExecutablePath();
        AssociationResult result = WindowsFileAssociation.Register(exePath, selected);
        RefreshStatusText(result.Success ? $"已注册：{string.Join(", ", result.Extensions)}" : result.Message);
        MessageBox.Show(this, result.Message, result.Success ? "注册完成" : "注册失败", MessageBoxButton.OK,
            result.Success ? MessageBoxImage.Information : MessageBoxImage.Warning);
    }

    private void Unregister_Click(object sender, RoutedEventArgs e)
    {
        WindowsFileAssociation.UnregisterAll();
        foreach (var cb in _checkBoxes)
            cb.IsChecked = false;

        RefreshStatusText("已清除全部本应用打开方式注册项。");
        MessageBox.Show(this, "已清除本应用的全部 Windows 打开方式注册项。", "已清除", MessageBoxButton.OK, MessageBoxImage.Information);
    }

    private void OpenDefaultApps_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            WindowsFileAssociation.OpenWindowsDefaultAppsSettings();
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, $"无法打开系统默认应用设置：{ex.Message}", "提示", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }
}
