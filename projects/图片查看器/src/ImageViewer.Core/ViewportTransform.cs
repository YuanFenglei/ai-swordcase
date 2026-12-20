namespace ImageViewer.Core;

public enum WheelBehavior
{
    ScrollVertical = 0,
    Zoom = 1,
    SwitchImage = 2
}

public enum BrowseMode
{
    Single = 0,
    ContinuousStrip = 1
}

/// <summary>
/// Pure viewport transform math for pan, zoom-at-cursor, fit-to-window, and fit-to-width.
/// </summary>
public sealed class ViewportTransform
{
    public const double MinScale = 0.05;
    public const double MaxScale = 32.0;

    public double Scale { get; private set; } = 1.0;
    public double OffsetX { get; private set; }
    public double OffsetY { get; private set; }

    public void Reset()
    {
        Scale = 1.0;
        OffsetX = 0;
        OffsetY = 0;
    }

    public void FitToWindow(double contentWidth, double contentHeight, double viewportWidth, double viewportHeight, double padding = 24.0)
    {
        if (contentWidth <= 0 || contentHeight <= 0 || viewportWidth <= 0 || viewportHeight <= 0)
        {
            Reset();
            return;
        }

        double availW = Math.Max(1.0, viewportWidth - padding * 2);
        double availH = Math.Max(1.0, viewportHeight - padding * 2);
        double fitScale = Math.Min(availW / contentWidth, availH / contentHeight);
        // Avoid upscaling tiny images beyond 100% on initial fit unless user zooms in
        Scale = ClampScale(Math.Min(1.0, fitScale));
        CenterContent(contentWidth, contentHeight, viewportWidth, viewportHeight);
    }

    public void FitToWidth(double contentWidth, double contentHeight, double viewportWidth, double viewportHeight, double padding = 24.0, bool alignTop = true)
    {
        if (contentWidth <= 0 || contentHeight <= 0 || viewportWidth <= 0 || viewportHeight <= 0)
        {
            Reset();
            return;
        }

        double availW = Math.Max(1.0, viewportWidth - padding * 2);
        Scale = ClampScale(availW / contentWidth);
        double scaledW = contentWidth * Scale;
        double scaledH = contentHeight * Scale;
        OffsetX = (viewportWidth - scaledW) * 0.5;
        OffsetY = alignTop && scaledH > viewportHeight
            ? padding
            : (viewportHeight - scaledH) * 0.5;
    }

    public void SetActualSizeCentered(double contentWidth, double contentHeight, double viewportWidth, double viewportHeight)
    {
        Scale = 1.0;
        CenterContent(contentWidth, contentHeight, viewportWidth, viewportHeight);
    }

    public void CenterContent(double contentWidth, double contentHeight, double viewportWidth, double viewportHeight)
    {
        OffsetX = (viewportWidth - contentWidth * Scale) * 0.5;
        OffsetY = (viewportHeight - contentHeight * Scale) * 0.5;
    }

    /// <summary>
    /// Zooms by factor while keeping the point (anchorX, anchorY) in viewport coordinates stationary.
    /// </summary>
    public void ZoomAt(double factor, double anchorX, double anchorY)
    {
        if (factor <= 0 || double.IsNaN(factor) || double.IsInfinity(factor))
            return;

        double oldScale = Scale;
        double newScale = ClampScale(oldScale * factor);
        if (Math.Abs(newScale - oldScale) < 1e-9)
            return;

        double ratio = newScale / oldScale;
        OffsetX = anchorX - (anchorX - OffsetX) * ratio;
        OffsetY = anchorY - (anchorY - OffsetY) * ratio;
        Scale = newScale;
    }

    public void PanBy(double deltaX, double deltaY)
    {
        OffsetX += deltaX;
        OffsetY += deltaY;
    }

    /// <summary>
    /// Keeps at least a small margin of the image visible inside the viewport so it cannot be dragged completely off-screen.
    /// </summary>
    public void ClampToViewport(double contentWidth, double contentHeight, double viewportWidth, double viewportHeight, double minVisibleMargin = 60.0)
    {
        if (contentWidth <= 0 || contentHeight <= 0 || viewportWidth <= 0 || viewportHeight <= 0)
            return;

        double scaledW = contentWidth * Scale;
        double scaledH = contentHeight * Scale;

        double marginX = Math.Min(minVisibleMargin, scaledW * 0.5);
        double marginY = Math.Min(minVisibleMargin, scaledH * 0.5);

        double minX = marginX - scaledW;
        double maxX = viewportWidth - marginX;
        double minY = marginY - scaledH;
        double maxY = viewportHeight - marginY;

        OffsetX = Math.Clamp(OffsetX, minX, maxX);
        OffsetY = Math.Clamp(OffsetY, minY, maxY);
    }

    public static double ClampScale(double scale) => Math.Clamp(scale, MinScale, MaxScale);
}
