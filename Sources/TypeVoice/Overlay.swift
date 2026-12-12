import AppKit

/// A small pill near the bottom of the screen while recording: language badge and a level meter.
/// It never takes focus, so the text still goes to the app you were typing in.
@MainActor
final class Overlay {
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 132, height: 36),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let label = NSTextField(labelWithString: "")
    private let meter = LevelMeter()

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let background = NSVisualEffectView(frame: panel.contentLayoutRect)
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 18
        background.layer?.masksToBounds = true
        panel.contentView = background

        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .labelColor
        let row = NSStackView(views: [meter, label])
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: background.centerYAnchor),
            meter.widthAnchor.constraint(equalToConstant: 34),
            meter.heightAnchor.constraint(equalToConstant: 18),
        ])
    }

    func show(_ text: String, meter showsMeter: Bool) {
        label.stringValue = text
        meter.isHidden = !showsMeter
        meter.level = 0
        panel.setContentSize(NSSize(width: showsMeter ? 96 : max(96, label.intrinsicContentSize.width + 36), height: 36))
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + 48))
        }
        panel.orderFrontRegardless()
    }

    /// Rises at once, falls gently, so the meter doesn't flicker between words.
    func setLevel(_ level: Float) { meter.level = max(CGFloat(level), meter.level - 0.12) }

    func hide() { panel.orderOut(nil) }
}

/// Five bars that rise with the microphone level, each a little differently, so it looks like a voice.
private final class LevelMeter: NSView {
    var level: CGFloat = 0 {
        didSet {
            bars = weights.map { min(1, level * $0 * 1.3 * .random(in: 0.85...1.15)) }
            needsDisplay = true
        }
    }
    private let weights: [CGFloat] = [0.65, 0.85, 1, 0.85, 0.65]
    private var bars: [CGFloat] = [0, 0, 0, 0, 0]

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemRed.setFill()
        let barWidth: CGFloat = 4, gap = (bounds.width - barWidth * 5) / 4
        for (i, share) in bars.enumerated() {
            let height = max(barWidth, bounds.height * share)
            let bar = NSRect(x: CGFloat(i) * (barWidth + gap), y: (bounds.height - height) / 2, width: barWidth, height: height)
            NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
        }
    }
}
