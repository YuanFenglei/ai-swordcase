using ImageViewer.Core;

int passed = 0;
int failed = 0;

void AssertTrue(bool condition, string name)
{
    if (condition)
    {
        passed++;
        Console.WriteLine($"[PASS] {name}");
    }
    else
    {
        failed++;
        Console.WriteLine($"[FAIL] {name}");
    }
}

void AssertNear(double actual, double expected, string name, double tol = 1e-6)
{
    AssertTrue(Math.Abs(actual - expected) <= tol, $"{name} (expected={expected}, actual={actual})");
}

// 1. NaturalStringComparer
var names = new List<string> { "page10.png", "page2.png", "page1.png", "page20.png" };
names.Sort(NaturalStringComparer.Instance);
AssertTrue(
    names.SequenceEqual(["page1.png", "page2.png", "page10.png", "page20.png"]),
    "NaturalStringComparer sorts numeric suffixes numerically");

// 2. ViewportTransform.FitToWindow
var vp = new ViewportTransform();
vp.FitToWindow(2000, 1000, 1032, 632, padding: 16);
AssertNear(vp.Scale, 0.5, "FitToWindow scales 2000px to 1000px (0.5)");
AssertNear(vp.OffsetX, 16, "FitToWindow centers horizontally");
AssertNear(vp.OffsetY, 66, "FitToWindow centers vertically");

// 3. ViewportTransform.FitToWidth (long image)
vp.FitToWidth(1000, 5000, 1032, 800, padding: 16, alignTop: true);
AssertNear(vp.Scale, 1.0, "FitToWidth scales width 1000 to 1000");
AssertNear(vp.OffsetY, 16, "FitToWidth aligns tall image to top");

// 4. ViewportTransform.PanBy & ClampToViewport
vp.PanBy(0, -300);
AssertNear(vp.OffsetY, -284, "PanBy moves vertical offset downward by 300px");
vp.ClampToViewport(1000, 5000, 1032, 800, minVisibleMargin: 60);
AssertNear(vp.OffsetY, -284, "ClampToViewport preserves valid scroll offset");

vp.PanBy(5000, 0);
vp.ClampToViewport(1000, 5000, 1032, 800, minVisibleMargin: 60);
AssertNear(vp.OffsetX, 1032 - 60, "ClampToViewport prevents dragging image completely off right edge");

// 5. ViewportTransform.ZoomAt keeps anchor point stationary
vp.Reset();
vp.SetActualSizeCentered(1000, 1000, 1000, 1000); // Scale=1, Offset=(0,0)
double anchorX = 300, anchorY = 400;
double imgXBefore = (anchorX - vp.OffsetX) / vp.Scale;
double imgYBefore = (anchorY - vp.OffsetY) / vp.Scale;
vp.ZoomAt(2.0, anchorX, anchorY);
double imgXAfter = (anchorX - vp.OffsetX) / vp.Scale;
double imgYAfter = (anchorY - vp.OffsetY) / vp.Scale;
AssertNear(vp.Scale, 2.0, "ZoomAt doubles scale");
AssertNear(imgXAfter, imgXBefore, "ZoomAt preserves anchor X in image space");
AssertNear(imgYAfter, imgYBefore, "ZoomAt preserves anchor Y in image space");

// 6. ImageFileScanner
string tempDir = Path.Combine(Path.GetTempPath(), "ImageViewerTest_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(tempDir);
try
{
    string f1 = Path.Combine(tempDir, "1.png");
    string f2 = Path.Combine(tempDir, "2.jpg");
    string f10 = Path.Combine(tempDir, "10.webp");
    string txt = Path.Combine(tempDir, "readme.txt");
    File.WriteAllText(f1, "");
    File.WriteAllText(f2, "");
    File.WriteAllText(f10, "");
    File.WriteAllText(txt, "");

    var singleRes = ImageFileScanner.CollectImages([f2]);
    AssertTrue(singleRes.Files.Count == 3, "CollectImages(single file) finds 3 supported images and skips txt");
    AssertTrue(singleRes.InitialIndex == 1, "CollectImages(single file) selects clicked file index");
    AssertTrue(Path.GetFileName(singleRes.Files[2]) == "10.webp", "CollectImages sorts naturally");

    var dirRes = ImageFileScanner.CollectImages([tempDir]);
    AssertTrue(dirRes.Files.Count == 3 && dirRes.InitialIndex == 0, "CollectImages(directory) opens at index 0");
}
finally
{
    Directory.Delete(tempDir, recursive: true);
}

// 7. SlidingWindowPolicy.ComputeLoadRange
var policy = new SlidingWindowPolicy(windowSize: 10, hysteresisMargin: 2);
var rStart = policy.ComputeLoadRange(0, 100);
AssertTrue(rStart == new IndexRange(0, 9), "ComputeLoadRange at start(0) is [0..9]");
var rMid = policy.ComputeLoadRange(50, 100);
AssertTrue(rMid == new IndexRange(46, 55), "ComputeLoadRange at middle(50) is [46..55] (10 items)");
var rEnd = policy.ComputeLoadRange(99, 100);
AssertTrue(rEnd == new IndexRange(90, 99), "ComputeLoadRange at end(99) is [90..99]");
var rSmall = policy.ComputeLoadRange(2, 4);
AssertTrue(rSmall == new IndexRange(0, 3), "ComputeLoadRange on 4-item folder is [0..3]");

// 8. SlidingWindowPolicy.ComputeDiff nearest-first & capped
var loaded = new HashSet<int>();
var diffInit = policy.ComputeDiff(20, 100, loaded);
AssertTrue(diffInit.LoadRange == new IndexRange(16, 25), "Diff initial load range is [16..25]");
AssertTrue(diffInit.ToLoad.Count == 10 && diffInit.ToLoad[0] == 20, "Diff loads 10 items starting from center(20)");
AssertTrue(diffInit.ToUnload.Count == 0, "Diff initial has 0 unloads");

foreach (int idx in diffInit.ToLoad) loaded.Add(idx);

// 9. Hysteresis anti-thrashing: moving 20 -> 21 -> 20 within margin causes 0 unloads
var diffStep1 = policy.ComputeDiff(21, 100, loaded);
AssertTrue(diffStep1.ToLoad.SequenceEqual([26]), "Step 20->21 loads only index 26");
AssertTrue(diffStep1.ToUnload.Count == 0, "Step 20->21 keeps index 16 in hysteresis (0 unloads)");
foreach (int idx in diffStep1.ToLoad) loaded.Add(idx);

var diffBack = policy.ComputeDiff(20, 100, loaded);
AssertTrue(diffBack.ToLoad.Count == 0 && diffBack.ToUnload.Count == 0, "Step 21->20 back within hysteresis causes 0 loads & 0 unloads");

// 10. Large jump eviction: jumping 20 -> 80 unloads old window and loads [76..85]
var diffJump = policy.ComputeDiff(80, 100, loaded);
AssertTrue(diffJump.ToUnload.Count == loaded.Count, "Jump 20->80 unloads all old window items");
AssertTrue(diffJump.ToLoad.Count == 10 && diffJump.ToLoad[0] == 80, "Jump 20->80 loads 10 items around 80");

// 11. WindowLoadScheduler rapid debounce & BeginScrub/EndScrub anti-thrashing
var settledCenters = new List<int>();
using (var scheduler = new WindowLoadScheduler(TimeSpan.FromMilliseconds(60), (center, ct) =>
{
    lock (settledCenters) settledCenters.Add(center);
    return Task.CompletedTask;
}))
{
    foreach (int c in new[] { 10, 20, 30, 40, 50 })
    {
        scheduler.RequestCenter(c);
        Thread.Sleep(5);
    }
    Thread.Sleep(140);
    AssertTrue(settledCenters.Count == 1 && settledCenters[0] == 50, "Debounce collapses rapid requests to final center 50");

    settledCenters.Clear();
    scheduler.BeginScrub();
    foreach (int c in new[] { 55, 65, 75, 85 })
    {
        scheduler.RequestCenter(c);
        Thread.Sleep(5);
    }
    Thread.Sleep(100);
    AssertTrue(settledCenters.Count == 0, "BeginScrub suppresses all loads while dragging");

    scheduler.EndScrub(80);
    Thread.Sleep(60);
    AssertTrue(settledCenters.Count == 1 && settledCenters[0] == 80, "EndScrub immediately loads final target 80");
}

// Closing must wait even for a superseded decoder that has already seen cancellation.
var oldDecode = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
var runningDecode = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
var started = new List<CancellationToken>();
using (var scheduler = new WindowLoadScheduler(TimeSpan.FromMinutes(1), (center, token) =>
{
    started.Add(token);
    return center == 1 ? oldDecode.Task : runningDecode.Task;
}))
{
    scheduler.RequestCenter(1, immediate: true);
    scheduler.RequestCenter(2, immediate: true);
    scheduler.RequestCenter(3); // Still debouncing at shutdown.
    var closing = scheduler.DisposeAsync().AsTask();
    scheduler.RequestCenter(4, immediate: true);
    AssertTrue(started.Count == 2 && started.All(t => t.IsCancellationRequested),
        "Closing cancels previous loads and suppresses queued and new work");
    runningDecode.SetResult();
    AssertTrue(!closing.IsCompleted && !scheduler.DisposeAsync().IsCompleted,
        "Repeated close waits for superseded decoders before disposal");
    oldDecode.SetResult();
    await closing.WaitAsync(TimeSpan.FromSeconds(5));
}

// 12. GalleryLayoutCalculator offsets & binary search center lookup
double[] sizes = [100, 200, 300, 400];
double[] offsets = GalleryLayoutCalculator.ComputeOffsets(sizes, spacing: 10);
AssertTrue(offsets.SequenceEqual([0, 110, 320, 630]), "ComputeOffsets computes cumulative offsets with spacing");
int foundCenter = GalleryLayoutCalculator.FindCenterIndex(offsets, sizes, viewportStart: 300, viewportExtent: 200);
AssertTrue(foundCenter == 2, "FindCenterIndex finds item 2 covering viewport midpoint 400");

// 13. RecentFolderStore path-only persistence, deduplication, cap, remove, clear, and resilience
string recentDir = Path.Combine(Path.GetTempPath(), "ImageViewerRecentTest_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(recentDir);
try
{
    string storePath = Path.Combine(recentDir, "recent_folders.json");
    var store = new RecentFolderStore(storePath, maxItems: 3);

    AssertTrue(store.Load().Count == 0, "RecentFolderStore.Load returns empty when file missing");

    string dirA = Path.Combine(recentDir, "画集A");
    string dirB = Path.Combine(recentDir, "画集B");
    string dirC = Path.Combine(recentDir, "画集C");
    string dirD = Path.Combine(recentDir, "画集D");

    store.Record(dirA + Path.DirectorySeparatorChar);
    store.Record(dirB);
    var afterRevisit = store.Record(dirA.ToUpperInvariant());
    AssertTrue(
        afterRevisit.Count == 2 &&
        string.Equals(afterRevisit[0], RecentFolderStore.NormalizePath(dirA), StringComparison.OrdinalIgnoreCase) &&
        string.Equals(afterRevisit[1], RecentFolderStore.NormalizePath(dirB), StringComparison.OrdinalIgnoreCase),
        "RecentFolderStore moves revisited path to top and deduplicates case-insensitively");

    // Verify JSON stores ONLY plain path strings
    string rawJson = File.ReadAllText(storePath);
    var parsedArray = System.Text.Json.JsonSerializer.Deserialize<string[]>(rawJson);
    AssertTrue(
        parsedArray is { Length: 2 } &&
        string.Equals(parsedArray[0], RecentFolderStore.NormalizePath(dirA), StringComparison.OrdinalIgnoreCase),
        "RecentFolderStore persists only plain path string array");

    store.Record(dirC);
    var capped = store.Record(dirD);
    AssertTrue(
        capped.Count == 3 &&
        capped[0] == RecentFolderStore.NormalizePath(dirD) &&
        !capped.Contains(RecentFolderStore.NormalizePath(dirB), StringComparer.OrdinalIgnoreCase),
        "RecentFolderStore enforces maxItems limit");

    var afterRemove = new RecentFolderStore(storePath, maxItems: 3).Remove(dirC);
    AssertTrue(afterRemove.Count == 2 && !afterRemove.Contains(RecentFolderStore.NormalizePath(dirC), StringComparer.OrdinalIgnoreCase),
        "RecentFolderStore.Remove persists across fresh instances");

    var afterClear = store.Clear();
    AssertTrue(afterClear.Count == 0 && new RecentFolderStore(storePath, maxItems: 3).Load().Count == 0,
        "RecentFolderStore.Clear clears and persists empty list");

    File.WriteAllText(storePath, "{ invalid json !!!");
    AssertTrue(store.Load().Count == 0, "RecentFolderStore.Load safely handles corrupt JSON");
}
finally
{
    Directory.Delete(recentDir, recursive: true);
}

// 14. RecentPathTreeBuilder path hierarchy & single-child compression (never scans disk)
AssertTrue(RecentPathTreeBuilder.Build([]).Count == 0, "RecentPathTreeBuilder returns empty for empty input");

var singleTree = RecentPathTreeBuilder.Build([@"F:\图库\漫画\第1话"]);
AssertTrue(
    singleTree.Count == 1 &&
    singleTree[0].Label == @"F:\图库\漫画\第1话" &&
    singleTree[0].IsOpenedFolder &&
    singleTree[0].OpenedCount == 1 &&
    singleTree[0].Children.Count == 0,
    "RecentPathTreeBuilder compresses single opened path without redundant root chain");

var multiTree = RecentPathTreeBuilder.Build(
[
    @"F:\图库\漫画\海贼王\第10话",
    @"F:\图库\漫画\海贼王\第2话",
    @"f:\图库\漫画\海贼王\第2话\",
    @"F:\图库\漫画\火影\第1话",
    @"D:\素材\UI"
]);
AssertTrue(multiTree.Count == 2, "RecentPathTreeBuilder produces 2 compressed roots (D:\\素材\\UI and F:\\图库\\漫画)");
AssertTrue(
    multiTree[0].Label == @"D:\素材\UI" && multiTree[0].IsOpenedFolder && multiTree[0].OpenedCount == 1,
    "D:\\素材\\UI compresses to a direct opened leaf");

var fRoot = multiTree[1];
AssertTrue(
    fRoot.Label == @"F:\图库\漫画" && !fRoot.IsOpenedFolder && fRoot.OpenedCount == 3 && fRoot.Children.Count == 2,
    "F:\\图库\\漫画 compresses common unopened prefix with OpenedCount=3");
AssertTrue(
    fRoot.Children[0].Label == "海贼王" &&
    !fRoot.Children[0].IsOpenedFolder &&
    fRoot.Children[0].Children.Count == 2 &&
    fRoot.Children[0].Children[0].Label == "第2话" &&
    fRoot.Children[0].Children[1].Label == "第10话",
    "Child 海贼王 groups naturally sorted chapters (第2话 before 第10话)");
AssertTrue(
    fRoot.Children[1].Label == @"火影\第1话" && fRoot.Children[1].IsOpenedFolder,
    "Child 火影\\第1话 compresses unopened parent 火影");

var parentAndChildTree = RecentPathTreeBuilder.Build([@"F:\A\B", @"F:\A\B\C"]);
AssertTrue(
    parentAndChildTree.Count == 1 &&
    parentAndChildTree[0].Label == @"F:\A\B" &&
    parentAndChildTree[0].IsOpenedFolder &&
    parentAndChildTree[0].OpenedCount == 2 &&
    parentAndChildTree[0].Children.Count == 1 &&
    parentAndChildTree[0].Children[0].Label == "C" &&
    parentAndChildTree[0].Children[0].IsOpenedFolder,
    "Parent and child both opened keeps parent as opened node with child C");

// 15. FileAssociationSpec normalization, ProgId, and command formatting
AssertTrue(FileAssociationSpec.NormalizeExtension("webp") == ".webp", "NormalizeExtension adds leading dot");
AssertTrue(FileAssociationSpec.NormalizeExtension(" .WEBP ") == ".webp", "NormalizeExtension trims and lowercases");
AssertTrue(FileAssociationSpec.NormalizeExtension(".txt") == string.Empty, "NormalizeExtension rejects unsupported extension");
AssertTrue(FileAssociationSpec.GetProgId(".webp") == "WanjianImageViewer.webp", "GetProgId formats WanjianImageViewer.webp");

string cmd = FileAssociationSpec.BuildOpenCommand(@"F:\我的\万剑匣\projects\图片查看器\ImageViewer.exe");
AssertTrue(cmd == "\"F:\\我的\\万剑匣\\projects\\图片查看器\\ImageViewer.exe\" \"%1\"", "BuildOpenCommand quotes exe path and %1");

var normExts = FileAssociationSpec.NormalizeExtensions(["webp", ".PNG", "webp", ".txt", ".jpg"]);
AssertTrue(normExts.SequenceEqual([".webp", ".png", ".jpg"]), "NormalizeExtensions deduplicates and filters invalid extensions");

// 16. FolderAliasStore separate persistence & RecentPathTreeBuilder alias rendering
string aliasTestDir = Path.Combine(Path.GetTempPath(), "ImageViewerAliasTest_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(aliasTestDir);
try
{
    string recentPathFile = Path.Combine(aliasTestDir, "recent_folders.json");
    string aliasFile = Path.Combine(aliasTestDir, "folder_aliases.json");

    var folderStore = new RecentFolderStore(recentPathFile);
    var aliasStore = new FolderAliasStore(aliasFile);

    AssertTrue(aliasStore.Load().Count == 0, "FolderAliasStore.Load returns empty when missing");

    string comicDir = @"F:\video\漫画\凡修h\21";
    string groupDir = @"F:\video\漫画\凡修h";
    string siblingDir = @"F:\video\漫画\凡修h\22";

    folderStore.Record(comicDir);
    folderStore.Record(siblingDir);

    var aliases = aliasStore.SetAlias(comicDir + "\\", "凡人修仙传 第21话");
    aliases = aliasStore.SetAlias(groupDir, "凡人修仙传");
    AssertTrue(
        aliases.Count == 2 &&
        aliases[comicDir] == "凡人修仙传 第21话" &&
        aliases[groupDir] == "凡人修仙传",
        "FolderAliasStore persists normalized path->alias dictionary");

    // Verify recent_folders.json stays strictly plain paths (separate from aliases)
    var savedPaths = System.Text.Json.JsonSerializer.Deserialize<string[]>(File.ReadAllText(recentPathFile));
    AssertTrue(savedPaths is { Length: 2 } && savedPaths[0] == siblingDir && savedPaths[1] == comicDir,
        "RecentFolderStore remains pure path array separate from FolderAliasStore");

    // Verify tree applies aliases while keeping real FullPath intact
    var aliasedTree = RecentPathTreeBuilder.Build(folderStore.Load(), new FolderAliasStore(aliasFile).Load());
    AssertTrue(
        aliasedTree.Count == 1 &&
        aliasedTree[0].Label == "凡人修仙传" &&
        aliasedTree[0].HasAlias &&
        aliasedTree[0].FullPath == groupDir &&
        aliasedTree[0].Children.Count == 2 &&
        aliasedTree[0].Children[0].Label == "22" &&
        !aliasedTree[0].Children[0].HasAlias &&
        aliasedTree[0].Children[1].Label == "凡人修仙传 第21话" &&
        aliasedTree[0].Children[1].HasAlias &&
        aliasedTree[0].Children[1].FullPath == comicDir,
        "RecentPathTreeBuilder applies aliases to group and leaf while preserving real FullPath");

    // Single compressed path with alias should keep alias directly instead of prepending F:\...
    var singleAliasedTree = RecentPathTreeBuilder.Build([comicDir], aliases);
    AssertTrue(
        singleAliasedTree.Count == 1 &&
        singleAliasedTree[0].Label == "凡人修仙传 第21话" &&
        singleAliasedTree[0].HasAlias &&
        singleAliasedTree[0].FullPath == comicDir,
        "Single compressed path with alias displays alias cleanly without ancestor prefix");

    // Whitespace alias removes alias (restores original name)
    aliases = aliasStore.SetAlias(comicDir, "   ");
    AssertTrue(!aliases.ContainsKey(comicDir), "SetAlias with whitespace removes alias");

    aliases = aliasStore.RemoveAlias(groupDir);
    AssertTrue(aliases.Count == 0, "RemoveAlias removes entry and persists");

    File.WriteAllText(aliasFile, "{ bad json ");
    AssertTrue(aliasStore.Load().Count == 0, "FolderAliasStore.Load safely handles corrupt JSON");
}
finally
{
    Directory.Delete(aliasTestDir, recursive: true);
}

// 17. ZipImageSession zero-extraction reading, natural sorting, threshold fallback & resilience
string zipTestDir = Path.Combine(Path.GetTempPath(), "ImageViewerZipTest_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(zipTestDir);
try
{
    AssertTrue(ZipImageSession.IsSupportedArchive("comic.zip") && ZipImageSession.IsSupportedArchive("vol1.CBZ"),
        "IsSupportedArchive recognizes .zip and .cbz");
    AssertTrue(!ZipImageSession.IsSupportedArchive("comic.rar"),
        "IsSupportedArchive rejects unsupported .rar");

    string zipPath = Path.Combine(zipTestDir, "凡修_21.zip");
    byte[] payload1 = [1, 2, 3, 4, 5];
    byte[] payload2 = [10, 20, 30, 40];
    byte[] payload10 = [99, 98, 97];

    using (var fs = new FileStream(zipPath, FileMode.Create))
    using (var archive = new System.IO.Compression.ZipArchive(fs, System.IO.Compression.ZipArchiveMode.Create))
    {
        archive.CreateEntry("empty/");
        var macEntry = archive.CreateEntry("__MACOSX/._1.png");
        using (var s = macEntry.Open()) s.Write([0, 1]);

        var txtEntry = archive.CreateEntry("readme.txt");
        using (var s = txtEntry.Open()) s.Write("ignore"u8);

        var e10 = archive.CreateEntry("ch1/10.webp");
        using (var s = e10.Open()) s.Write(payload10);

        var e2 = archive.CreateEntry("ch1/2.webp");
        using (var s = e2.Open()) s.Write(payload2);

        var e1 = archive.CreateEntry("ch1/1.png");
        using (var s = e1.Open()) s.Write(payload1);
    }

    var inMemRes = ZipImageSession.Open(zipPath);
    AssertTrue(inMemRes.Success && inMemRes.Session is not null, "ZipImageSession.Open succeeds for valid zip");
    using (var session = inMemRes.Session!)
    {
        AssertTrue(session.IsInMemory, "Small zip opens in IsInMemory mode");
        AssertTrue(
            session.Entries.Count == 3 &&
            session.Entries[0].EntryFullName == "ch1/1.png" &&
            session.Entries[1].EntryFullName == "ch1/2.webp" &&
            session.Entries[2].EntryFullName == "ch1/10.webp",
            "ZipImageSession filters __MACOSX/txt/dirs and sorts entries naturally");

        byte[]? read2 = session.ReadEntryBytes("ch1/2.webp");
        AssertTrue(read2 is not null && read2.SequenceEqual(payload2), "ReadEntryBytes returns exact uncompressed bytes in memory");
        AssertTrue(Directory.GetFiles(zipTestDir).Length == 1, "Zero files extracted to disk");
    }

    // Threshold fallback to stream mode
    var streamRes = ZipImageSession.Open(zipPath, inMemoryThresholdBytes: 1);
    AssertTrue(streamRes.Success && streamRes.Session is not null, "ZipImageSession.Open succeeds in stream fallback mode");
    using (var streamSession = streamRes.Session!)
    {
        AssertTrue(!streamSession.IsInMemory, "Archive exceeding threshold uses stream mode");
        byte[]? read10 = streamSession.ReadEntryBytes("ch1/10.webp");
        AssertTrue(read10 is not null && read10.SequenceEqual(payload10), "ReadEntryBytes works in stream mode");
    }

    // Corrupt zip and empty zip return clean failures
    string badZip = Path.Combine(zipTestDir, "broken.zip");
    File.WriteAllText(badZip, "not a zip archive");
    var badRes = ZipImageSession.Open(badZip);
    AssertTrue(!badRes.Success && badRes.Session is null && !string.IsNullOrEmpty(badRes.ErrorMessage),
        "Corrupt archive fails cleanly without throwing");

    string emptyZip = Path.Combine(zipTestDir, "empty.zip");
    using (var fs = new FileStream(emptyZip, FileMode.Create))
    using (var archive = new System.IO.Compression.ZipArchive(fs, System.IO.Compression.ZipArchiveMode.Create))
    {
        var txt = archive.CreateEntry("only.txt");
        using var s = txt.Open();
        s.Write("hello"u8);
    }
    var emptyRes = ZipImageSession.Open(emptyZip);
    AssertTrue(!emptyRes.Success && emptyRes.Session is null, "Archive without supported images fails cleanly");

    // Tree & alias integration with .zip path
    var zipTree = RecentPathTreeBuilder.Build(
        [zipPath, @"F:\video\漫画\21"],
        new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase) { [zipPath] = "凡修ZIP包" });
    AssertTrue(zipTree.Any(n => n.Label == "凡修ZIP包" && n.HasAlias && n.FullPath == zipPath),
        "RecentPathTreeBuilder supports aliasing .zip paths cleanly");
}
finally
{
    Directory.Delete(zipTestDir, recursive: true);
}

// 18. ImageFileScanner.EnumerateDirectoryArchives & RecentFolderStore.RecordMany
string archiveDirTest = Path.Combine(Path.GetTempPath(), "ImageViewerArchiveDir_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(archiveDirTest);
try
{
    string z10 = Path.Combine(archiveDirTest, "vol10.zip");
    string z2 = Path.Combine(archiveDirTest, "vol2.cbz");
    string z1 = Path.Combine(archiveDirTest, "vol1.zip");
    string rar = Path.Combine(archiveDirTest, "ignore.rar");
    string txt = Path.Combine(archiveDirTest, "readme.txt");
    File.WriteAllText(z10, "");
    File.WriteAllText(z2, "");
    File.WriteAllText(z1, "");
    File.WriteAllText(rar, "");
    File.WriteAllText(txt, "");

    var foundArchives = ImageFileScanner.EnumerateDirectoryArchives(archiveDirTest);
    AssertTrue(
        foundArchives.Count == 3 &&
        Path.GetFileName(foundArchives[0]) == "vol1.zip" &&
        Path.GetFileName(foundArchives[1]) == "vol2.cbz" &&
        Path.GetFileName(foundArchives[2]) == "vol10.zip",
        "EnumerateDirectoryArchives finds .zip/.cbz, skips .rar/.txt, and sorts naturally");

    string storeFile = Path.Combine(archiveDirTest, "recent_many.json");
    var manyStore = new RecentFolderStore(storeFile, maxItems: 5);
    manyStore.Record(@"F:\other\prev");
    var batchRecorded = manyStore.RecordMany([z1, z2, z1.ToUpperInvariant(), z10]);
    AssertTrue(
        batchRecorded.Count == 4 &&
        string.Equals(batchRecorded[0], z1, StringComparison.OrdinalIgnoreCase) &&
        string.Equals(batchRecorded[1], z2, StringComparison.OrdinalIgnoreCase) &&
        string.Equals(batchRecorded[2], z10, StringComparison.OrdinalIgnoreCase) &&
        batchRecorded[3] == @"F:\other\prev",
        "RecordMany preserves input order, deduplicates case-insensitively, and keeps prior entries");
}
finally
{
    Directory.Delete(archiveDirTest, recursive: true);
}

// 19. OpenBatchResolver multi-target (archives, folders, loose images, mixed, budget)
string batchDir = Path.Combine(Path.GetTempPath(), "ImageViewerBatchTest_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(batchDir);
try
{
    string folderA = Path.Combine(batchDir, "FolderA");
    string folderB = Path.Combine(batchDir, "FolderB");
    string looseDir = Path.Combine(batchDir, "Loose");
    Directory.CreateDirectory(folderA);
    Directory.CreateDirectory(folderB);
    Directory.CreateDirectory(looseDir);

    string a1 = Path.Combine(folderA, "001.jpg");
    string a2 = Path.Combine(folderA, "002.jpg");
    string b1 = Path.Combine(folderB, "001.png");
    string l1 = Path.Combine(looseDir, "cover1.webp");
    string l2 = Path.Combine(looseDir, "cover2.webp");
    File.WriteAllBytes(a1, [1]);
    File.WriteAllBytes(a2, [2]);
    File.WriteAllBytes(b1, [3]);
    File.WriteAllBytes(l1, [4]);
    File.WriteAllBytes(l2, [5]);

    string zip1 = Path.Combine(batchDir, "Pack01.zip");
    string zip2 = Path.Combine(batchDir, "Pack02.cbz");
    string badZipPath = Path.Combine(batchDir, "Corrupt.zip");
    byte[] z1Payload = [11, 12, 13];
    byte[] z2Payload = [21, 22, 23];

    using (var fs = new FileStream(zip1, FileMode.Create))
    using (var z = new System.IO.Compression.ZipArchive(fs, System.IO.Compression.ZipArchiveMode.Create))
    {
        var e = z.CreateEntry("01.jpg");
        using var s = e.Open();
        s.Write(z1Payload);
    }
    using (var fs = new FileStream(zip2, FileMode.Create))
    using (var z = new System.IO.Compression.ZipArchive(fs, System.IO.Compression.ZipArchiveMode.Create))
    {
        var e = z.CreateEntry("01.png");
        using var s = e.Open();
        s.Write(z2Payload);
    }
    File.WriteAllText(badZipPath, "corrupted zip");

    // Test 1: multiple archives -> opens ONLY first-selected (zip2), records BOTH [zip2, zip1]
    var multiZipRes = OpenBatchResolver.Resolve([zip2, zip1]);
    try
    {
        AssertTrue(
            multiZipRes.Success &&
            multiZipRes.ActiveTargetPath == zip2 &&
            multiZipRes.ActiveZipSession is not null &&
            multiZipRes.ActiveZipSession.ArchivePath == zip2 &&
            multiZipRes.Entries.Count == 1 &&
            multiZipRes.Entries[0].FileName == "01.png" &&
            multiZipRes.ActiveZipSession.ReadEntryBytes(multiZipRes.Entries[0].SourcePath)!.SequenceEqual(z2Payload) &&
            multiZipRes.RecentPathsToRecord.SequenceEqual([zip2, zip1]),
            "OpenBatchResolver opens only first-selected archive (zip2) and records all archives in sidebar");
    }
    finally
    {
        multiZipRes.ActiveZipSession?.Dispose();
    }

    // Test 2: multiple folders -> opens ONLY first-selected (folderB), records BOTH [folderB, folderA]
    var multiDirRes = OpenBatchResolver.Resolve([folderB, folderA]);
    AssertTrue(
        multiDirRes.Success &&
        multiDirRes.ActiveTargetPath == folderB &&
        multiDirRes.Entries.Count == 1 &&
        multiDirRes.Entries[0].FileName == "001.png" &&
        multiDirRes.RecentPathsToRecord.SequenceEqual([folderB, folderA]),
        "OpenBatchResolver opens only first-selected folder (folderB) and records both folders");

    // Test 3: mixed targets starting with loose image l2 -> opens Loose/ at l2, records [Loose, folderA, zip1]
    var mixedRes = OpenBatchResolver.Resolve([l2, folderA, zip1]);
    try
    {
        AssertTrue(
            mixedRes.Success &&
            mixedRes.ActiveZipSession is null &&
            mixedRes.ActiveTargetPath == looseDir &&
            mixedRes.Entries.Count == 2 &&
            mixedRes.InitialIndex == 1 &&
            mixedRes.Entries[mixedRes.InitialIndex].FileName == "cover2.webp" &&
            mixedRes.RecentPathsToRecord.SequenceEqual([looseDir, folderA, zip1]),
            "OpenBatchResolver opens Loose/ positioned at first-selected image l2 and records all paths");
    }
    finally
    {
        mixedRes.ActiveZipSession?.Dispose();
    }

    // Test 4: corrupt first target falls back cleanly to next valid target
    var fallbackRes = OpenBatchResolver.Resolve([badZipPath, zip1]);
    try
    {
        AssertTrue(
            fallbackRes.Success &&
            fallbackRes.ActiveTargetPath == zip1 &&
            fallbackRes.SkippedWarnings.Count == 1 &&
            fallbackRes.ActiveZipSession is not null &&
            fallbackRes.Entries.Count == 1 &&
            fallbackRes.Entries[0].FileName == "01.jpg",
            "OpenBatchResolver skips corrupt first zip with warning and opens next valid zip1");
    }
    finally
    {
        fallbackRes.ActiveZipSession?.Dispose();
    }

    // Test 5: multiple loose images in same folder -> opens sibling list positioned at first-selected l2
    var looseRes = OpenBatchResolver.Resolve([l2, l1]);
    AssertTrue(
        looseRes.Success &&
        looseRes.ActiveTargetPath == looseDir &&
        looseRes.Entries.Count == 2 &&
        looseRes.InitialIndex == 1 &&
        looseRes.Entries[looseRes.InitialIndex].FileName == "cover2.webp",
        "OpenBatchResolver opens multiple loose images positioned at first-selected image");
}
finally
{
    Directory.Delete(batchDir, recursive: true);
}

// 19. Startup missing-path pruning for RecentFolderStore & FolderAliasStore
string pruneTestDir = Path.Combine(Path.GetTempPath(), "ImageViewerPruneTest_" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(pruneTestDir);
try
{
    string keepDir = Path.Combine(pruneTestDir, "KeepDir");
    string deadDir = Path.Combine(pruneTestDir, "DeadDir");
    string groupDir = Path.Combine(pruneTestDir, "GroupDir");
    Directory.CreateDirectory(keepDir);
    Directory.CreateDirectory(deadDir);
    Directory.CreateDirectory(groupDir);

    string keepZip = Path.Combine(groupDir, "Keep.zip");
    string deadZip = Path.Combine(groupDir, "Dead.cbz");
    File.WriteAllBytes(keepZip, [1, 2, 3]);
    File.WriteAllBytes(deadZip, [4, 5, 6]);

    string recentFile = Path.Combine(pruneTestDir, "recent_folders.json");
    string aliasFile = Path.Combine(pruneTestDir, "folder_aliases.json");

    var folderStore = new RecentFolderStore(recentFile);
    folderStore.RecordMany([keepDir, deadDir, keepZip, deadZip]);

    var aliasStore = new FolderAliasStore(aliasFile);
    aliasStore.SetAlias(groupDir, "分组保留");
    aliasStore.SetAlias(keepZip, "图包保留");
    aliasStore.SetAlias(deadDir, "失效目录");
    aliasStore.SetAlias(deadZip, "失效图包");

    // Delete one folder and one archive before startup prune
    Directory.Delete(deadDir, recursive: true);
    File.Delete(deadZip);

    var pruneRes = folderStore.PruneMissing();
    AssertTrue(
        pruneRes.RemainingPaths.SequenceEqual([keepDir, keepZip]) &&
        pruneRes.RemovedPaths.SequenceEqual([deadDir, deadZip]) &&
        folderStore.Load().SequenceEqual([keepDir, keepZip]),
        "RecentFolderStore.PruneMissing removes deleted directory and archive while preserving order");

    // Second run with nothing missing should not rewrite file timestamp
    DateTime mtimeBefore = File.GetLastWriteTimeUtc(recentFile);
    Thread.Sleep(30);
    var noopPrune = folderStore.PruneMissing();
    DateTime mtimeAfter = File.GetLastWriteTimeUtc(recentFile);
    AssertTrue(
        noopPrune.RemovedPaths.Count == 0 &&
        noopPrune.RemainingPaths.SequenceEqual([keepDir, keepZip]) &&
        mtimeBefore == mtimeAfter,
        "RecentFolderStore.PruneMissing does not rewrite disk when all paths exist");

    var prunedAliases = aliasStore.PruneMissing();
    AssertTrue(
        prunedAliases.Count == 2 &&
        prunedAliases[groupDir] == "分组保留" &&
        prunedAliases[keepZip] == "图包保留" &&
        !prunedAliases.ContainsKey(deadDir) &&
        !prunedAliases.ContainsKey(deadZip) &&
        aliasStore.Load().Count == 2,
        "FolderAliasStore.PruneMissing removes orphan aliases while keeping existing group and archive aliases");
}
finally
{
    Directory.Delete(pruneTestDir, recursive: true);
}

// Adaptive reading budget, replacement accounting and viewport priority.
{
    const long mb = ReadingCache.MiB;
    var cache = new ReadingCache();
    var released = new List<int>();
    var visible = new IndexRange(3, 3);
    bool Put(int i, long size) => cache.Admit(i, size * mb, ReadingCache.Ceiling, visible, released.Add);
    AssertTrue(ReadingCache.Budget(20000 * mb, 0) == 4096 * mb, "Reading budget caps at 4 GiB");
    AssertTrue(ReadingCache.Budget(1500 * mb, 500 * mb) == 128 * mb, "Pressure keeps only a small working budget");
    AssertTrue(ReadingCache.Budget(5120 * mb, 1024 * mb) == 1536 * mb, "Budget includes cached bytes");
    AssertTrue(Put(1,1024) && Put(2,1024) && Put(3,2048) && cache.Bytes == ReadingCache.Ceiling, "Exact boundary uses 64-bit counters");
    cache.Touch(1);
    AssertTrue(Put(4,1024) && released.SequenceEqual([2]), "Revisit updates LRU");
    AssertTrue(Put(3,3072) && cache.Bytes == 4096 * mb && released.SequenceEqual([2,1]), "Upgrade charges only the size difference");
    AssertTrue(!Put(3,4097) && cache.Count == 2, "Oversize replacement keeps previous bitmap");
    cache.Trim(128 * mb, visible, released.Add);
    AssertTrue(cache.Count == 1 && released.SequenceEqual([2,1,4]), "Pressure preserves visible bitmap");
    cache.Clear();
    AssertTrue(cache.Bytes == 0 && cache.Count == 0, "Closing resets cache");
    var view = new IndexRange(4,6);
    var region = new IndexRange(2,8);
    AssertTrue(ReadingCache.Plan(view,region,5,1).SequenceEqual([5,4,6,7,3,8,2]), "Visible before forward prefetch");
    AssertTrue(ReadingCache.Plan(view,region,5,-1).SequenceEqual([5,4,6,3,7,2,8]), "Reverse swaps prefetch priority");
}

Console.WriteLine($"\nTotal: {passed} passed, {failed} failed.");
return failed == 0 ? 0 : 1;
