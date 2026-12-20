using System.Windows;

namespace ImageViewer;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        if (HandleAssociationCli(e.Args))
            return;

        var window = new MainWindow(e.Args);
        window.Show();
    }

    private bool HandleAssociationCli(string[] args)
    {
        if (args.Length == 0)
            return false;

        bool silent = args.Any(a => string.Equals(a, "--silent", StringComparison.OrdinalIgnoreCase));

        if (args.Any(a => string.Equals(a, "--register", StringComparison.OrdinalIgnoreCase)))
        {
            var exts = args
                .Where(a => !a.StartsWith("--", StringComparison.Ordinal))
                .ToList();
            if (exts.Count == 0)
                exts.Add(".webp");

            AssociationResult result = WindowsFileAssociation.Register(WindowsFileAssociation.GetExecutablePath(), exts);
            if (!silent)
            {
                MessageBox.Show(
                    result.Message,
                    result.Success ? "图片查看器 - 打开方式注册" : "注册失败",
                    MessageBoxButton.OK,
                    result.Success ? MessageBoxImage.Information : MessageBoxImage.Warning);
            }
            Shutdown(result.Success ? 0 : 1);
            return true;
        }

        if (args.Any(a => string.Equals(a, "--unregister", StringComparison.OrdinalIgnoreCase)))
        {
            WindowsFileAssociation.UnregisterAll();
            if (!silent)
            {
                MessageBox.Show(
                    "已清除“图片查看器”的 Windows 打开方式注册。",
                    "图片查看器 - 取消注册",
                    MessageBoxButton.OK,
                    MessageBoxImage.Information);
            }
            Shutdown(0);
            return true;
        }

        return false;
    }
}
