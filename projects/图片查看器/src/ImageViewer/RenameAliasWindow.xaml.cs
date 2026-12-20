using System.Windows;

namespace ImageViewer;

public partial class RenameAliasWindow : Window
{
    public string? ResultAlias { get; private set; }

    public RenameAliasWindow(string realPath, string? currentAlias)
    {
        InitializeComponent();
        TxtRealPath.Text = $"实际路径：{realPath}";
        TxtAlias.Text = currentAlias ?? string.Empty;

        Loaded += (_, _) =>
        {
            TxtAlias.Focus();
            TxtAlias.SelectAll();
        };
    }

    private void Save_Click(object sender, RoutedEventArgs e)
    {
        string trimmed = TxtAlias.Text.Trim();
        ResultAlias = string.IsNullOrEmpty(trimmed) ? null : trimmed;
        DialogResult = true;
    }

    private void Reset_Click(object sender, RoutedEventArgs e)
    {
        ResultAlias = null;
        DialogResult = true;
    }
}
