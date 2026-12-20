using System.Collections.ObjectModel;
using System.ComponentModel;
using System.IO;
using System.Runtime.CompilerServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ImageViewer.Core;
using Microsoft.Win32;

namespace ImageViewer;

public sealed class GalleryImageItem : INotifyPropertyChanged
{
    private ImageSource? _imageSource;
    private double _displayWidth;
    private double _displayHeight;
    private Thickness _itemMargin;
    private bool _isLoadFailed;

    public required int Index { get; init; }
    public required string FilePath { get; init; }
    public required string FileName { get; init; }
    public ZipImageSession? ArchiveSession { get; init; }
    public bool IsArchiveEntry => ArchiveSession is not null;

    public double AspectRatio { get; set; } = 4.0 / 3.0;
    public bool HasKnownAspectRatio { get; set; }
    public int PixelWidth { get; set; }
    public int PixelHeight { get; set; }

    public string PlaceholderTitle => $"#{Index + 1} · {FileName}";

    public bool IsLoadFailed
    {
        get => _isLoadFailed;
        set
        {
            if (_isLoadFailed == value) return;
            _isLoadFailed = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(PlaceholderSubtext));
        }
    }

    public string PlaceholderSubtext =>
        IsLoadFailed ? "文件已移动、加密或无法加载" : "正在加载…";

    public ImageSource? ImageSource
    {
        get => _imageSource;
        set
        {
            if (ReferenceEquals(_imageSource, value)) return;
            _imageSource = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(IsLoaded));
        }
    }

    public bool IsLoaded => _imageSource is not null;

    public double DisplayWidth
    {
        get => _displayWidth;
        set
        {
            if (Math.Abs(_displayWidth - value) < 0.1) return;
            _displayWidth = value;
            OnPropertyChanged();
        }
    }

    public double DisplayHeight
    {
        get => _displayHeight;
        set
        {
            if (Math.Abs(_displayHeight - value) < 0.1) return;
            _displayHeight = value;
            OnPropertyChanged();
        }
    }

    public Thickness ItemMargin
    {
        get => _itemMargin;
        set
        {
            if (_itemMargin == value) return;
            _itemMargin = value;
            OnPropertyChanged();
        }
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    private void OnPropertyChanged([CallerMemberName] string? name = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
}

public sealed class RecentFolderItem
{
    public required string FullPath { get; init; }
    public string? Alias { get; init; }

    public string DisplayName
    {
        get
        {
            if (!string.IsNullOrWhiteSpace(Alias))
                return Alias;

            string trimmed = FullPath.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            string name = Path.GetFileName(trimmed);
            return string.IsNullOrEmpty(name) ? FullPath : name;
        }
    }

    public string TooltipText =>
        !string.IsNullOrWhiteSpace(Alias) ? $"{Alias}\n实际路径：{FullPath}" : FullPath;
}

public sealed class RecentTreeNodeViewModel : INotifyPropertyChanged
{
    private bool _isExpanded = true;
    private bool _isSelected;

    public required string Label { get; init; }
    public required string FullPath { get; init; }
    public required bool IsOpenedFolder { get; init; }
    public bool HasAlias { get; init; }
    public required int OpenedCount { get; init; }
    public ObservableCollection<RecentTreeNodeViewModel> Children { get; } = [];

    public string GroupCountText => IsOpenedFolder ? string.Empty : $"({OpenedCount})";
    public string TooltipText => HasAlias ? $"{Label}\n实际路径：{FullPath}" : FullPath;

    public bool IsExpanded
    {
        get => _isExpanded;
        set
        {
            if (_isExpanded == value) return;
            _isExpanded = value;
            OnPropertyChanged();
        }
    }

    public bool IsSelected
    {
        get => _isSelected;
        set
        {
            if (_isSelected == value) return;
            _isSelected = value;
            OnPropertyChanged();
        }
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    private void OnPropertyChanged([CallerMemberName] string? name = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
}

public partial class MainWindow : Window, INotifyPropertyChanged
{
    private const double ItemSpacing = 8.0;
    private const double GalleryPadding = 16.0;
    private const double MinPrimaryDimension = 220.0;
    private const double MaxPrimaryDimension = 3600.0;
    private const double SidebarDefaultWidth = 248.0;
    private const double SidebarMinWidth = 180.0;
    private const double SidebarMaxWidth = 600.0;
    private const double GalleryMinWidth = 320.0;

    private readonly ObservableCollection<GalleryImageItem> _galleryItems = [];
    private readonly ObservableCollection<RecentFolderItem> _recentFolders = [];
    private readonly ObservableCollection<RecentTreeNodeViewModel> _recentTreeRoots = [];
    private readonly WindowLoadScheduler _scheduler;
    private readonly SemaphoreSlim _decodeSemaphore = new(2, 2);
    private readonly RecentFolderStore _recentFolderStore;
    private readonly FolderAliasStore _folderAliasStore;
    private Dictionary<string, string> _folderAliases = new(StringComparer.OrdinalIgnoreCase);

    private LayoutOrientation _orientation = LayoutOrientation.Vertical;
    private double _primaryDimension = 860.0;
    private double[] _itemSizes = [];
    private double[] _itemOffsets = [];
    private int _currentCenterIndex = -1;

    private bool _isSidebarExpanded = true;
    private double _sidebarWidth = SidebarDefaultWidth;
    private bool _isPathTreeView = true;
    private bool _savedSidebarExpandedBeforeFullscreen;
    private bool _isUpdatingRecentList;
    private string? _currentFolderPath;
    private ZipImageSession? _activeZipSession;
    private readonly HashSet<Task> _pendingBatches = [];
    private readonly CancellationTokenSource _closing = new();
    private bool _readyToClose;
    private int _loadGeneration;

    private bool _isUpdatingSliderFromScroll;
    private bool _isScrubbingSlider;
    private bool _isDraggingGallery;
    private Point _lastDragPoint;

    private bool _isFullscreen;
    private WindowStyle _savedWindowStyle;
    private WindowState _savedWindowState;
    private ResizeMode _savedResizeMode;

    public Orientation CurrentPanelOrientation =>
        _orientation == LayoutOrientation.Vertical ? Orientation.Vertical : Orientation.Horizontal;

    public event PropertyChangedEventHandler? PropertyChanged;

    public MainWindow(string[]? startupArgs = null)
    {
        _scheduler = new WindowLoadScheduler(TimeSpan.Zero, OnWindowSettledAsync);
        _recentFolderStore = new RecentFolderStore(RecentFolderStore.GetDefaultStoragePath());
        _folderAliasStore = new FolderAliasStore(FolderAliasStore.GetDefaultStoragePath());
        var startupPrune = _recentFolderStore.PruneMissing();
        _folderAliases = _folderAliasStore.PruneMissing();
        InitializeComponent();

        WorkspaceGrid.SizeChanged += (_, _) => UpdateSidebarMaxWidth();
        InitReading();
        _playback.Tick += PlaybackTick;
        RecentFoldersList.ItemsSource = _recentFolders;
        RecentFoldersTree.ItemsSource = _recentTreeRoots;
        ProgressSlider.AddHandler(Thumb.DragStartedEvent, new DragStartedEventHandler(ProgressSlider_DragStarted));
        ProgressSlider.AddHandler(Thumb.DragCompletedEvent, new DragCompletedEventHandler(ProgressSlider_DragCompleted));

        RefreshRecentFolders(startupPrune.RemainingPaths);
        ApplySidebarVisibility();
        ApplyRecentViewModeUi();
        UpdateOrientationUi();
        UpdateUiState();

        if (startupPrune.RemovedPaths.Count > 0 && (startupArgs is null || startupArgs.Length == 0))
        {
            TxtHint.Text = $"启动已自动清理 {startupPrune.RemovedPaths.Count} 条已移动或失效的路径记录";
        }

        if (startupArgs is { Length: > 0 })
        {
            Loaded += (_, _) => LoadFromPaths(startupArgs);
        }
    }

    protected override async void OnClosing(CancelEventArgs e)
    {
        base.OnClosing(e);
        if (_readyToClose || e.Cancel)
            return;

        e.Cancel = true;
        if (_closing.IsCancellationRequested)
            return;

        PausePlayback();
        _closing.Cancel();
        _pressure.Stop();
        _settle.Stop();
        ((UIElement)Content).IsEnabled = false;
        TxtHint.Text = "正在结束加载并释放图片…";
        Task decoders = _scheduler.DisposeAsync().AsTask();
        try
        {
            await Task.WhenAll(_pendingBatches.Append(decoders));
        }
        catch (OperationCanceledException) when (_closing.IsCancellationRequested)
        {
            // A queued batch was cancelled before it opened a file.
        }
        catch (Exception ex)
        {
            System.Diagnostics.Trace.TraceError(ex.ToString());
        }

        ClearGallery();
        _activeZipSession?.Dispose();
        _activeZipSession = null;
        _decodeSemaphore.Dispose();
        // Even an empty queue can finish synchronously inside the first Closing event.
        await Dispatcher.InvokeAsync(() =>
        {
            _readyToClose = true;
            Close();
        });
    }

    protected override void OnClosed(EventArgs e)
    {
        _closing.Dispose();
        base.OnClosed(e);
    }

    private async void LoadFromPaths(IEnumerable<string> paths)
    {
        if (_closing.IsCancellationRequested)
            return;
        var pathList = paths.Where(p => !string.IsNullOrWhiteSpace(p)).ToList();
        if (pathList.Count == 0)
            return;

        PausePlayback();
        Task batch = LoadBatchAsync(pathList);
        _pendingBatches.Add(batch);
        try
        {
            await batch;
        }
        catch (OperationCanceledException) when (_closing.IsCancellationRequested) { }
        catch (Exception ex)
        {
            if (!_closing.IsCancellationRequested)
                MessageBox.Show(this, ex.Message, "无法加载图片", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
        finally
        {
            _pendingBatches.Remove(batch);
        }
    }

    private async Task LoadBatchAsync(IReadOnlyList<string> pathList)
    {
        int gen = ++_loadGeneration;
        string defaultHint = "左键拖拽平移 · 滚轮连续滑动 · Ctrl+滚轮缩放 · 拖拽进度条快速跳转";

        bool mightContainArchiveOrMulti = pathList.Count > 1 ||
            pathList.Any(p => ZipImageSession.IsSupportedArchive(p) || Directory.Exists(p));
        if (mightContainArchiveOrMulti)
        {
            TxtHint.Text = pathList.Count > 1
                ? $"正在收录选中的 {pathList.Count} 个目标并打开首项..."
                : $"正在只读加载：{Path.GetFileName(pathList[0])}...";
        }

        CancellationToken token = _closing.Token;
        OpenBatchResult batch = await Task.Run(() => OpenBatchResolver.Resolve(pathList, cancellationToken: token), token);
        if (token.IsCancellationRequested || gen != _loadGeneration)
        {
            batch.ActiveZipSession?.Dispose();
            return;
        }

        if (!batch.Success)
        {
            TxtHint.Text = defaultHint;
            MessageBox.Show(this, batch.ErrorMessage ?? "未找到支持的图片文件或 ZIP/CBZ 图包。", "提示", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        _scheduler.Reset();
        _activeZipSession?.Dispose();
        _activeZipSession = batch.ActiveZipSession;

        ClearGallery();

        for (int i = 0; i < batch.Entries.Count; i++)
        {
            ResolvedGalleryEntry entry = batch.Entries[i];
            _galleryItems.Add(new GalleryImageItem
            {
                Index = i,
                FilePath = entry.SourcePath,
                FileName = entry.FileName,
                ArchiveSession = entry.ArchiveSession
            });
        }

        _primaryDimension = ComputeDefaultPrimaryDimension();
        RecalculateItemDimensions();

        int initialIndex = Math.Clamp(batch.InitialIndex, 0, _galleryItems.Count - 1);
        _currentCenterIndex = initialIndex;
        _currentFolderPath = !string.IsNullOrWhiteSpace(batch.ActiveTargetPath)
            ? RecentFolderStore.NormalizePath(batch.ActiveTargetPath)
            : null;

        if (batch.RecentPathsToRecord.Count == 1)
        {
            RefreshRecentFolders(_recentFolderStore.Record(batch.RecentPathsToRecord[0]));
        }
        else if (batch.RecentPathsToRecord.Count > 1)
        {
            RefreshRecentFolders(_recentFolderStore.RecordMany(batch.RecentPathsToRecord));
        }

        _isUpdatingSliderFromScroll = true;
        ProgressSlider.Maximum = Math.Max(0, _galleryItems.Count - 1);
        ProgressSlider.Value = initialIndex;
        ProgressSlider.IsEnabled = _galleryItems.Count > 1;
        _isUpdatingSliderFromScroll = false;

        string activeName = _currentFolderPath is not null
            ? Path.GetFileName(_currentFolderPath.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar))
            : string.Empty;
        if (string.IsNullOrEmpty(activeName) && _currentFolderPath is not null)
            activeName = _currentFolderPath;

        if (batch.RecentPathsToRecord.Count > 1)
        {
            string warnSuffix = batch.SkippedWarnings.Count > 0
                ? $"（跳过 {batch.SkippedWarnings.Count} 个无效项）"
                : string.Empty;
            TxtHint.Text = $"已收录 {batch.RecentPathsToRecord.Count} 个路径到左侧列表，当前打开：{activeName}{warnSuffix}";
        }
        else if (_activeZipSession is not null)
        {
            TxtHint.Text = _activeZipSession.IsInMemory
                ? "ZIP 整包已读入内存（零解压落盘）· 按需解码 · 动态缓存"
                : "ZIP 大包只读流模式（零解压落盘）· 按需解码 · 动态缓存";
        }
        else
        {
            TxtHint.Text = defaultHint;
        }

        UpdateOrientationUi();
        UpdateUiState();
        GalleryScrollViewer.UpdateLayout();
        ScrollToItemIndex(initialIndex, alignStart: true);
        CheckMemory();
        _pressure.Start();
        RequestVisible();
    }

    private void ClearGallery()
    {
        foreach (var item in _galleryItems)
            item.ImageSource = null;
        _pressure.Stop();
        _settle.Stop();
        _fast = false;
        _direction = 0;
        _lastScroll = 0;
        _requested = new(0, -1);
        _cache.Clear();
        _realized.Clear();
        _itemSizes = _itemOffsets = [];
        GalleryCanvas.Width = GalleryCanvas.Height = 0;
        _galleryItems.Clear();
    }

    private double ComputeDefaultPrimaryDimension()
    {
        double vw = GalleryScrollViewer.ViewportWidth > 0 ? GalleryScrollViewer.ViewportWidth : Math.Max(600, ActualWidth - 80);
        double vh = GalleryScrollViewer.ViewportHeight > 0 ? GalleryScrollViewer.ViewportHeight : Math.Max(420, ActualHeight - 180);

        double target = _orientation == LayoutOrientation.Vertical
            ? vw - GalleryPadding * 2 - 24
            : vh - GalleryPadding * 2 - 24;

        return Math.Clamp(target, MinPrimaryDimension, MaxPrimaryDimension);
    }

    private void RecalculateItemDimensions()
    {
        int count = _galleryItems.Count;
        if (count == 0)
        {
            _itemSizes = [];
            _itemOffsets = [];
            return;
        }

        _itemSizes = new double[count];
        for (int i = 0; i < count; i++)
        {
            var item = _galleryItems[i];
            ApplyDimensionsToItem(item);
            _itemSizes[i] = _orientation == LayoutOrientation.Vertical ? item.DisplayHeight : item.DisplayWidth;
        }

        _itemOffsets = GalleryLayoutCalculator.ComputeOffsets(_itemSizes, ItemSpacing);
        Realize();
        TxtZoom.Text = $"{Math.Round(_primaryDimension)}px";
    }

    private void ApplyDimensionsToItem(GalleryImageItem item)
    {
        double ratio = Math.Clamp(item.AspectRatio, 0.1, 10.0);
        if (_orientation == LayoutOrientation.Vertical)
        {
            item.DisplayWidth = _primaryDimension;
            item.DisplayHeight = Math.Max(120, _primaryDimension / ratio);
            item.ItemMargin = new Thickness(0, 0, 0, ItemSpacing);
        }
        else
        {
            item.DisplayHeight = _primaryDimension;
            item.DisplayWidth = Math.Max(120, _primaryDimension * ratio);
            item.ItemMargin = new Thickness(0, 0, ItemSpacing, 0);
        }
    }

    private void ScrollToItemIndex(int index, bool alignStart)
    {
        if (index < 0 || index >= _itemOffsets.Length)
            return;

        double targetOffset = GalleryPadding + _itemOffsets[index];
        if (!alignStart)
        {
            double extent = _orientation == LayoutOrientation.Vertical
                ? GalleryScrollViewer.ViewportHeight
                : GalleryScrollViewer.ViewportWidth;
            double itemCenter = targetOffset + _itemSizes[index] * 0.5;
            targetOffset = Math.Max(0, itemCenter - extent * 0.5);
        }

        if (_orientation == LayoutOrientation.Vertical)
            GalleryScrollViewer.ScrollToVerticalOffset(targetOffset);
        else
            GalleryScrollViewer.ScrollToHorizontalOffset(targetOffset);
    }

    private void UpdateOrientationUi()
    {
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(CurrentPanelOrientation)));

        string zipSuffix = _activeZipSession is null
            ? string.Empty
            : _activeZipSession.IsInMemory ? " · ZIP内存" : " · ZIP流";

        if (_orientation == LayoutOrientation.Vertical)
        {
            BtnVertical.Style = (Style)FindResource("AccentButtonStyle");
            BtnHorizontal.Style = (Style)FindResource("ToolbarButtonStyle");
            GalleryCanvas.HorizontalAlignment = HorizontalAlignment.Center;
            GalleryCanvas.VerticalAlignment = VerticalAlignment.Top;
            GalleryScrollViewer.VerticalScrollBarVisibility = ScrollBarVisibility.Visible;
            GalleryScrollViewer.HorizontalScrollBarVisibility = ScrollBarVisibility.Auto;
            TxtLayoutMode.Text = "竖铺" + zipSuffix;
        }
        else
        {
            BtnVertical.Style = (Style)FindResource("ToolbarButtonStyle");
            BtnHorizontal.Style = (Style)FindResource("AccentButtonStyle");
            GalleryCanvas.HorizontalAlignment = HorizontalAlignment.Left;
            GalleryCanvas.VerticalAlignment = VerticalAlignment.Center;
            GalleryScrollViewer.VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
            GalleryScrollViewer.HorizontalScrollBarVisibility = ScrollBarVisibility.Visible;
            TxtLayoutMode.Text = "横铺" + zipSuffix;
        }
    }

    private void UpdateUiState()
    {
        bool hasImages = _galleryItems.Count > 0;
        BtnPlayback.IsEnabled = hasImages;
        EmptyStatePanel.Visibility = hasImages ? Visibility.Collapsed : Visibility.Visible;

        if (hasImages && _currentCenterIndex >= 0 && _currentCenterIndex < _galleryItems.Count)
        {
            var current = _galleryItems[_currentCenterIndex];
            TxtFileName.Text = current.FileName;
            TxtFileName.ToolTip = current.FilePath;
            string aliasPrefix = _currentFolderPath is not null &&
                                 _folderAliases.TryGetValue(_currentFolderPath, out string? activeAlias) &&
                                 !string.IsNullOrWhiteSpace(activeAlias)
                ? $"[{activeAlias}] "
                : string.Empty;
            Title = $"{aliasPrefix}{current.FileName} ({_currentCenterIndex + 1}/{_galleryItems.Count}) - 图片查看器";
            TxtDimensions.Text = current.PixelWidth > 0 ? $"{current.PixelWidth} × {current.PixelHeight}" : "等待窗口加载";
            TxtScrubIndex.Text = $"{_currentCenterIndex + 1} / {_galleryItems.Count}";
        }
        else
        {
            TxtFileName.Text = "未打开图片";
            TxtFileName.ToolTip = null;
            TxtDimensions.Text = string.Empty;
            TxtScrubIndex.Text = "0 / 0";
            Title = "图片查看器 - 连续拼接画廊";
        }

        UpdateWindowStatsText();
    }

    private void UpdateWindowStatsText()
    {
        if (_galleryItems.Count == 0)
        {
            TxtWindowStats.Text = "0 / 0 · 缓存 0 张";
            return;
        }

        int displayIndex = Math.Clamp(_currentCenterIndex, 0, _galleryItems.Count - 1) + 1;
        TxtWindowStats.Text = $"第 {displayIndex} / {_galleryItems.Count} 张 · 缓存 {_cache.Count} 张 · {_cache.Bytes / ReadingCache.MiB}/{_budget / ReadingCache.MiB} MiB";
    }

    private void SetOrientation(LayoutOrientation orientation)
    {
        if (_orientation == orientation) return;

        int anchorIndex = Math.Clamp(_currentCenterIndex, 0, Math.Max(0, _galleryItems.Count - 1));
        _orientation = orientation;
        UpdateOrientationUi();

        if (_galleryItems.Count > 0)
        {
            _primaryDimension = ComputeDefaultPrimaryDimension();
            RecalculateItemDimensions();
            GalleryScrollViewer.UpdateLayout();
            ScrollToItemIndex(anchorIndex, alignStart: true);
            _scheduler.RequestCenter(anchorIndex, immediate: true);
            UpdateUiState();
        }
    }

    private void AdjustPrimaryDimension(double factor)
    {
        if (_galleryItems.Count == 0) return;

        int anchorIndex = Math.Clamp(_currentCenterIndex, 0, _galleryItems.Count - 1);
        _primaryDimension = Math.Clamp(_primaryDimension * factor, MinPrimaryDimension, MaxPrimaryDimension);
        RecalculateItemDimensions();
        GalleryScrollViewer.UpdateLayout();
        ScrollToItemIndex(anchorIndex, alignStart: false);
        RequestVisible();
    }

    #region Toolbar & Layout Events

    private void OpenFile_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Title = "选择图片或 ZIP 图包",
            Filter = "图片与压缩图包|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.webp;*.tif;*.tiff;*.ico;*.zip;*.cbz|图片文件|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.webp;*.tif;*.tiff;*.ico|压缩图包 (*.zip;*.cbz)|*.zip;*.cbz|所有文件|*.*",
            Multiselect = true
        };
        if (dlg.ShowDialog(this) == true && dlg.FileNames.Length > 0)
        {
            LoadFromPaths(dlg.FileNames);
        }
    }

    private void OpenFolder_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFolderDialog
        {
            Title = "选择包含图片或图包的文件夹（可多选）",
            Multiselect = true
        };
        if (dlg.ShowDialog(this) == true)
        {
            string[] selected = dlg.FolderNames is { Length: > 0 }
                ? dlg.FolderNames
                : !string.IsNullOrWhiteSpace(dlg.FolderName) ? [dlg.FolderName] : [];
            if (selected.Length > 0)
            {
                LoadFromPaths(selected);
            }
        }
    }

    private void VerticalLayout_Click(object sender, RoutedEventArgs e) => SetOrientation(LayoutOrientation.Vertical);
    private void HorizontalLayout_Click(object sender, RoutedEventArgs e) => SetOrientation(LayoutOrientation.Horizontal);
    private void ZoomIn_Click(object sender, RoutedEventArgs e) => AdjustPrimaryDimension(1.15);
    private void ZoomOut_Click(object sender, RoutedEventArgs e) => AdjustPrimaryDimension(1.0 / 1.15);

    private void FitViewport_Click(object sender, RoutedEventArgs e)
    {
        if (_galleryItems.Count == 0) return;
        int anchorIndex = Math.Clamp(_currentCenterIndex, 0, _galleryItems.Count - 1);
        _primaryDimension = ComputeDefaultPrimaryDimension();
        RecalculateItemDimensions();
        GalleryScrollViewer.UpdateLayout();
        ScrollToItemIndex(anchorIndex, alignStart: false);
        RequestVisible();
    }

    private void ToggleFullscreen_Click(object sender, RoutedEventArgs e) => ToggleFullscreen();

    private void FileAssociation_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new FileAssociationWindow { Owner = this };
        dlg.ShowDialog();
    }

    private void ToggleFullscreen()
    {
        if (!_isFullscreen)
        {
            _savedWindowStyle = WindowStyle;
            _savedWindowState = WindowState;
            _savedResizeMode = ResizeMode;
            _savedSidebarExpandedBeforeFullscreen = _isSidebarExpanded;

            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.NoResize;
            WindowState = WindowState.Maximized;
            TopToolbar.Visibility = Visibility.Collapsed;
            BottomStatusBar.Visibility = Visibility.Collapsed;
            SetSidebarVisualVisible(false);
            BtnFullscreen.Content = "退出全屏";
            _isFullscreen = true;
        }
        else
        {
            TopToolbar.Visibility = Visibility.Visible;
            BottomStatusBar.Visibility = Visibility.Visible;
            WindowStyle = _savedWindowStyle;
            ResizeMode = _savedResizeMode;
            WindowState = _savedWindowState;
            _isSidebarExpanded = _savedSidebarExpandedBeforeFullscreen;
            ApplySidebarVisibility();
            BtnFullscreen.Content = "全屏";
            _isFullscreen = false;
        }
    }

    #endregion

    #region Recent Folders Sidebar

    private void RefreshRecentFolders(IReadOnlyList<string> paths)
    {
        _isUpdatingRecentList = true;
        try
        {
            _recentFolders.Clear();
            RecentFolderItem? selected = null;
            foreach (string path in paths)
            {
                _folderAliases.TryGetValue(path, out string? alias);
                var item = new RecentFolderItem { FullPath = path, Alias = alias };
                _recentFolders.Add(item);
                if (_currentFolderPath is not null &&
                    string.Equals(path, _currentFolderPath, StringComparison.OrdinalIgnoreCase))
                {
                    selected = item;
                }
            }

            _recentTreeRoots.Clear();
            foreach (RecentPathTreeNode rootNode in RecentPathTreeBuilder.Build(paths, _folderAliases))
            {
                _recentTreeRoots.Add(ConvertToTreeViewModel(rootNode));
            }

            TxtRecentEmpty.Visibility = _recentFolders.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
            RecentFoldersList.SelectedItem = selected;
        }
        finally
        {
            _isUpdatingRecentList = false;
        }
    }

    private RecentTreeNodeViewModel ConvertToTreeViewModel(RecentPathTreeNode node)
    {
        bool isSelected = node.IsOpenedFolder &&
                          _currentFolderPath is not null &&
                          string.Equals(node.FullPath, _currentFolderPath, StringComparison.OrdinalIgnoreCase);

        var vm = new RecentTreeNodeViewModel
        {
            Label = node.Label,
            FullPath = node.FullPath,
            IsOpenedFolder = node.IsOpenedFolder,
            HasAlias = node.HasAlias,
            OpenedCount = node.OpenedCount,
            IsExpanded = true,
            IsSelected = isSelected
        };

        foreach (RecentPathTreeNode child in node.Children)
        {
            vm.Children.Add(ConvertToTreeViewModel(child));
        }

        return vm;
    }

    private void ApplySidebarVisibility()
    {
        SetSidebarVisualVisible(_isSidebarExpanded);
        BtnToggleSidebar.Style = (Style)FindResource(_isSidebarExpanded ? "AccentButtonStyle" : "ToolbarButtonStyle");
        BtnToggleSidebar.Content = _isSidebarExpanded ? "☰ 最近目录" : "☰ 最近目录 ›";
    }

    private void SetSidebarVisualVisible(bool visible)
    {
        if (!visible)
        {
            if (RecentSidebar.Visibility == Visibility.Visible && SidebarColumn.ActualWidth >= SidebarMinWidth)
                _sidebarWidth = Math.Clamp(SidebarColumn.ActualWidth, SidebarMinWidth, SidebarMaxWidth);

            RecentSidebar.Visibility = Visibility.Collapsed;
            SidebarSplitter.Visibility = Visibility.Collapsed;
            SidebarColumn.MinWidth = 0;
            SidebarColumn.MaxWidth = double.PositiveInfinity;
            SidebarColumn.Width = new GridLength(0);
            return;
        }

        double maxAllowed = ComputeMaxSidebarWidth();
        _sidebarWidth = Math.Clamp(_sidebarWidth, SidebarMinWidth, maxAllowed);
        SidebarColumn.MinWidth = SidebarMinWidth;
        SidebarColumn.MaxWidth = maxAllowed;
        SidebarColumn.Width = new GridLength(_sidebarWidth);
        RecentSidebar.Visibility = Visibility.Visible;
        SidebarSplitter.Visibility = Visibility.Visible;
    }

    private double ComputeMaxSidebarWidth()
    {
        double availableWidth = WorkspaceGrid.ActualWidth;
        if (availableWidth <= 0)
            return SidebarMaxWidth;

        double splitterWidth = SidebarSplitter.Width > 0 ? SidebarSplitter.Width : 5.0;
        return Math.Max(SidebarMinWidth, Math.Min(SidebarMaxWidth, availableWidth - GalleryMinWidth - splitterWidth));
    }

    private void UpdateSidebarMaxWidth()
    {
        if (RecentSidebar.Visibility != Visibility.Visible)
            return;

        double maxAllowed = ComputeMaxSidebarWidth();
        SidebarColumn.MaxWidth = maxAllowed;
        double currentWidth = SidebarColumn.ActualWidth > 0 ? SidebarColumn.ActualWidth : _sidebarWidth;
        if (currentWidth > maxAllowed)
        {
            _sidebarWidth = maxAllowed;
            SidebarColumn.Width = new GridLength(maxAllowed);
        }
    }

    private void SidebarSplitter_DragCompleted(object sender, DragCompletedEventArgs e)
    {
        if (RecentSidebar.Visibility != Visibility.Visible)
            return;

        double maxAllowed = ComputeMaxSidebarWidth();
        _sidebarWidth = Math.Clamp(SidebarColumn.ActualWidth, SidebarMinWidth, maxAllowed);
        SidebarColumn.Width = new GridLength(_sidebarWidth);
    }

    private void ApplyRecentViewModeUi()
    {
        RecentFoldersTree.Visibility = _isPathTreeView ? Visibility.Visible : Visibility.Collapsed;
        RecentFoldersList.Visibility = _isPathTreeView ? Visibility.Collapsed : Visibility.Visible;
        BtnRecentViewMode.Content = _isPathTreeView ? "按路径" : "按时间";
    }

    private void ToggleSidebar_Click(object sender, RoutedEventArgs e)
    {
        _isSidebarExpanded = !_isSidebarExpanded;
        ApplySidebarVisibility();
    }

    private void ToggleRecentViewMode_Click(object sender, RoutedEventArgs e)
    {
        _isPathTreeView = !_isPathTreeView;
        ApplyRecentViewModeUi();
    }

    private void RecentFoldersTree_SelectedItemChanged(object sender, RoutedPropertyChangedEventArgs<object> e)
    {
        if (_isUpdatingRecentList || e.NewValue is not RecentTreeNodeViewModel node)
            return;

        if (!node.IsOpenedFolder)
        {
            node.IsExpanded = !node.IsExpanded;
            return;
        }

        OpenRecentFolderPath(node.FullPath);
    }

    private void RecentFoldersList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_isUpdatingRecentList || RecentFoldersList.SelectedItem is not RecentFolderItem item)
            return;

        OpenRecentFolderPath(item.FullPath);
    }

    private void OpenRecentFolderPath(string folderPath)
    {
        if (_currentFolderPath is not null &&
            string.Equals(folderPath, _currentFolderPath, StringComparison.OrdinalIgnoreCase))
            return;

        bool isArchive = ZipImageSession.IsSupportedArchive(folderPath);
        bool exists = isArchive ? File.Exists(folderPath) : Directory.Exists(folderPath);
        if (!exists)
        {
            string kind = isArchive ? "压缩包" : "目录";
            var answer = MessageBox.Show(
                this,
                $"{kind}不存在：\n{folderPath}\n\n是否从最近列表中移除？",
                "提示",
                MessageBoxButton.YesNo,
                MessageBoxImage.Question);
            if (answer == MessageBoxResult.Yes)
            {
                RefreshRecentFolders(_recentFolderStore.Remove(folderPath));
            }
            return;
        }

        LoadFromPaths([folderPath]);
    }

    private void RemoveRecentFolder_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (sender is Button { Tag: string path })
        {
            if (_currentFolderPath is not null &&
                string.Equals(path, _currentFolderPath, StringComparison.OrdinalIgnoreCase))
            {
                _currentFolderPath = null;
            }
            RefreshRecentFolders(_recentFolderStore.Remove(path));
        }
    }

    private void RenameRecentFolder_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (sender is not FrameworkElement { Tag: string path } || string.IsNullOrWhiteSpace(path))
            return;

        _folderAliases.TryGetValue(path, out string? currentAlias);
        var dlg = new RenameAliasWindow(path, currentAlias) { Owner = this };
        if (dlg.ShowDialog() == true)
        {
            _folderAliases = _folderAliasStore.SetAlias(path, dlg.ResultAlias);
            RefreshRecentFolders(_recentFolderStore.Load());
            UpdateUiState();
        }
    }

    private void ResetRecentFolderAlias_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (sender is not FrameworkElement { Tag: string path } || string.IsNullOrWhiteSpace(path))
            return;

        _folderAliases = _folderAliasStore.RemoveAlias(path);
        RefreshRecentFolders(_recentFolderStore.Load());
        UpdateUiState();
    }

    private void ClearRecentFolders_Click(object sender, RoutedEventArgs e)
    {
        if (_recentFolders.Count == 0) return;
        _currentFolderPath = null;
        RefreshRecentFolders(_recentFolderStore.Clear());
    }

    #endregion

    #region ScrollViewer Drag, Wheel & Scroll Events

    private void GalleryScrollViewer_SizeChanged(object sender, SizeChangedEventArgs e)
    {
        if (_galleryItems.Count > 0 && e.PreviousSize.Width <= 0)
        {
            _primaryDimension = ComputeDefaultPrimaryDimension();
            RecalculateItemDimensions();
        }
    }

    private void GalleryScrollViewer_ScrollChanged(object sender, ScrollChangedEventArgs e)
    {
        if (_galleryItems.Count == 0 || _itemOffsets.Length == 0 || _isScrubbingSlider)
            return;

        double viewportStart = (_orientation == LayoutOrientation.Vertical
            ? GalleryScrollViewer.VerticalOffset
            : GalleryScrollViewer.HorizontalOffset) - GalleryPadding;
        double viewportExtent = _orientation == LayoutOrientation.Vertical
            ? GalleryScrollViewer.ViewportHeight
            : GalleryScrollViewer.ViewportWidth;

        int center = GalleryLayoutCalculator.FindCenterIndex(_itemOffsets, _itemSizes, viewportStart, viewportExtent);
        if (center < 0) return;

        if (center != _currentCenterIndex)
        {
            _currentCenterIndex = center;
            _isUpdatingSliderFromScroll = true;
            ProgressSlider.Value = center;
            _isUpdatingSliderFromScroll = false;
            UpdateUiState();
        }

        TrackScroll(e);
    }

    private static bool IsClickOnScrollBar(object? originalSource)
    {
        var current = originalSource as DependencyObject;
        while (current is not null)
        {
            if (current is ScrollBar || current is Thumb)
                return true;
            current = VisualTreeHelper.GetParent(current);
        }
        return false;
    }

    private void GalleryScrollViewer_PreviewMouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        PausePlayback();
        if (_galleryItems.Count == 0 || IsClickOnScrollBar(e.OriginalSource))
            return;

        _isDraggingGallery = true;
        _lastDragPoint = e.GetPosition(GalleryScrollViewer);
        GalleryScrollViewer.CaptureMouse();
        GalleryScrollViewer.Cursor = Cursors.SizeAll;
    }

    private void GalleryScrollViewer_PreviewMouseMove(object sender, MouseEventArgs e)
    {
        if (!_isDraggingGallery) return;
        Point current = e.GetPosition(GalleryScrollViewer);
        Vector delta = current - _lastDragPoint;
        _lastDragPoint = current;

        GalleryScrollViewer.ScrollToHorizontalOffset(GalleryScrollViewer.HorizontalOffset - delta.X);
        GalleryScrollViewer.ScrollToVerticalOffset(GalleryScrollViewer.VerticalOffset - delta.Y);
    }

    private void GalleryScrollViewer_PreviewMouseLeftButtonUp(object sender, MouseEventArgs e)
    {
        if (!_isDraggingGallery) return;
        _isDraggingGallery = false;
        GalleryScrollViewer.ReleaseMouseCapture();
        GalleryScrollViewer.Cursor = Cursors.Arrow;
    }

    private void GalleryScrollViewer_PreviewMouseWheel(object sender, MouseWheelEventArgs e)
    {
        if (_galleryItems.Count == 0) return;

        PausePlayback();
        bool ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0;
        bool shift = (Keyboard.Modifiers & ModifierKeys.Shift) != 0;

        if (ctrl)
        {
            double factor = e.Delta > 0 ? 1.12 : 1.0 / 1.12;
            AdjustPrimaryDimension(factor);
            e.Handled = true;
            return;
        }

        double step = e.Delta * 1.15;
        if (_orientation == LayoutOrientation.Horizontal || shift)
            GalleryScrollViewer.ScrollToHorizontalOffset(GalleryScrollViewer.HorizontalOffset - step);
        else
            GalleryScrollViewer.ScrollToVerticalOffset(GalleryScrollViewer.VerticalOffset - step);

        e.Handled = true;
    }

    #endregion

    private readonly System.Windows.Threading.DispatcherTimer _playback = new()
    {
        Interval = TimeSpan.FromMilliseconds(16)
    };
    private readonly System.Diagnostics.Stopwatch _frameTime = new();

    private void Playback_Click(object sender, RoutedEventArgs e) => TogglePlayback();

    private void TogglePlayback()
    {
        if (_playback.IsEnabled)
        {
            PausePlayback();
            return;
        }
        if (_galleryItems.Count == 0 || _isScrubbingSlider || _closing.IsCancellationRequested) return;
        BtnPlayback.Content = "Ⅱ 暂停";
        _frameTime.Restart();
        _playback.Start();
    }

    private void PausePlayback()
    {
        if (!_playback.IsEnabled) return;
        _playback.Stop();
        _frameTime.Reset();
        BtnPlayback.Content = "▶ 自动播放";
    }

    private void PlaybackTick(object? sender, EventArgs e)
    {
        // Use elapsed time so slow frames do not change the rate or cause large jumps.
        double seconds = Math.Min(0.1, _frameTime.Elapsed.TotalSeconds);
        _frameTime.Restart();
        if (WindowState == WindowState.Minimized || _isDraggingGallery || _isScrubbingSlider)
        {
            PausePlayback();
            return;
        }
        var view = GalleryScrollViewer;
        double offset = Vertical ? view.VerticalOffset : view.HorizontalOffset;
        double end = Vertical ? view.ScrollableHeight : view.ScrollableWidth;
        double next = Math.Min(end, offset + Screen * PlaybackSpeed.Value * seconds / 8);
        if (Vertical) view.ScrollToVerticalOffset(next);
        else view.ScrollToHorizontalOffset(next);
        if (next >= end) PausePlayback();
    }

    #region Progress Slider Anti-Thrashing Scrubbing

    private void ProgressSlider_DragStarted(object sender, DragStartedEventArgs e)
    {
        PausePlayback();
        _isScrubbingSlider = true;
        _scheduler.BeginScrub();
    }

    private void ProgressSlider_DragCompleted(object sender, DragCompletedEventArgs e)
    {
        FinishSliderScrub();
    }

    private void ProgressSlider_PreviewMouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (_galleryItems.Count == 0) return;
        PausePlayback();
        _isScrubbingSlider = true;
        _scheduler.BeginScrub();
    }

    private void ProgressSlider_PreviewMouseLeftButtonUp(object sender, MouseButtonEventArgs e)
    {
        FinishSliderScrub();
    }

    private void ProgressSlider_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (_isUpdatingSliderFromScroll || _galleryItems.Count == 0)
            return;

        int targetIndex = Math.Clamp((int)Math.Round(e.NewValue), 0, _galleryItems.Count - 1);
        _currentCenterIndex = targetIndex;
        ScrollToItemIndex(targetIndex, alignStart: true);
        UpdateUiState();
    }

    private void FinishSliderScrub()
    {
        if (!_isScrubbingSlider) return;
        _isScrubbingSlider = false;
        if (_galleryItems.Count == 0) return;

        int targetIndex = Math.Clamp((int)Math.Round(ProgressSlider.Value), 0, _galleryItems.Count - 1);
        _currentCenterIndex = targetIndex;
        ScrollToItemIndex(targetIndex, alignStart: true);
        _fast = false;
        _scheduler.EndScrub(targetIndex);
        UpdateUiState();
    }

    #endregion

    #region Drag & Drop and Keyboard Shortcuts

    private void Window_PreviewDragOver(object sender, DragEventArgs e)
    {
        if (e.Data.GetDataPresent(DataFormats.FileDrop))
        {
            e.Effects = DragDropEffects.Copy;
            DropOverlay.Visibility = Visibility.Visible;
        }
        else
        {
            e.Effects = DragDropEffects.None;
        }
        e.Handled = true;
    }

    private void Window_PreviewDragLeave(object sender, DragEventArgs e)
    {
        DropOverlay.Visibility = Visibility.Collapsed;
    }

    private void Window_PreviewDrop(object sender, DragEventArgs e)
    {
        DropOverlay.Visibility = Visibility.Collapsed;
        if (e.Data.GetDataPresent(DataFormats.FileDrop) &&
            e.Data.GetData(DataFormats.FileDrop) is string[] paths &&
            paths.Length > 0)
        {
            LoadFromPaths(paths);
        }
        e.Handled = true;
    }

    private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        bool ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0;

        switch (e.Key)
        {
            case Key.P when Keyboard.Modifiers == ModifierKeys.None && _galleryItems.Count > 0:
                if (!e.IsRepeat) TogglePlayback();
                e.Handled = true;
                break;
            case Key.Home when _galleryItems.Count > 0:
                _currentCenterIndex = 0;
                ScrollToItemIndex(0, alignStart: true);
                _scheduler.RequestCenter(0, immediate: true);
                UpdateUiState();
                e.Handled = true;
                break;
            case Key.End when _galleryItems.Count > 0:
                int last = _galleryItems.Count - 1;
                _currentCenterIndex = last;
                ScrollToItemIndex(last, alignStart: true);
                _scheduler.RequestCenter(last, immediate: true);
                UpdateUiState();
                e.Handled = true;
                break;
            case Key.B when ctrl:
                _isSidebarExpanded = !_isSidebarExpanded;
                ApplySidebarVisibility();
                e.Handled = true;
                break;
            case Key.D0 or Key.NumPad0 when ctrl:
                FitViewport_Click(sender, e);
                e.Handled = true;
                break;
            case Key.Space when _galleryItems.Count > 0:
                SetOrientation(_orientation == LayoutOrientation.Vertical
                    ? LayoutOrientation.Horizontal
                    : LayoutOrientation.Vertical);
                e.Handled = true;
                break;
            case Key.F11:
                ToggleFullscreen();
                e.Handled = true;
                break;
            case Key.Escape when _isFullscreen:
                ToggleFullscreen();
                e.Handled = true;
                break;
        }
    }

    #endregion
}

