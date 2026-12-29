import Foundation
import UIKit
import AsyncDisplayKit
import Display
import ComponentFlow
import GlassBackgroundComponent

/// Bubbles: the system's edit menu of iOS 26 and 27 (measured in the simulator's Safari): a glass capsule with no arrow,
/// faint short lines between the actions and, when they do not all fit, a round chevron that opens them into a list.
final class ContextMenuNode: ASDisplayNode {
    private let isDark: Bool
    
    private let dismiss: () -> Void
    private let dismissOnTap: (UIView, CGPoint) -> Bool
    
    private let glassView = GlassBackgroundView()
    private let barView = UIView()
    private let barActionViews: [ContextMenuActionView]
    private var separatorViews: [UIView] = []
    private let moreButton = HighlightTrackingButton()
    private let moreBackgroundView = UIView()
    private let moreIconView = UIImageView()
    private let listView = UIScrollView()
    private let listActionViews: [ContextMenuActionView]
    
    private var isExpanded = false
    private var validLayout: ContainerViewLayout?
    
    var sourceRect: CGRect?
    var containerRect: CGRect?
    var centerHorizontally: Bool = false
    
    private var dismissedByTouchOutside = false
    private let catchTapsOutside: Bool
    
    private let feedback: HapticFeedback?
    
    init(actions: [ContextMenuAction], dismiss: @escaping () -> Void, dismissOnTap: @escaping (UIView, CGPoint) -> Bool, catchTapsOutside: Bool, hasHapticFeedback: Bool, isDark: Bool = true) {
        self.isDark = isDark
        self.dismiss = dismiss
        self.dismissOnTap = dismissOnTap
        self.catchTapsOutside = catchTapsOutside
        
        let hasIcons = actions.contains(where: { action in
            if case .text = action.content {
                return action.symbolName != nil
            }
            return true
        })
        self.barActionViews = actions.map { ContextMenuActionView(action: $0, style: .bar, isDark: isDark) }
        self.listActionViews = actions.map { ContextMenuActionView(action: $0, style: .list(hasIcons: hasIcons), isDark: isDark) }
        
        if hasHapticFeedback {
            self.feedback = HapticFeedback()
            self.feedback?.prepareImpact(.light)
        } else {
            self.feedback = nil
        }
        
        super.init()
    }
    
    override func didLoad() {
        super.didLoad()
        
        let color: UIColor = self.isDark ? .white : .black
        
        self.view.addSubview(self.glassView)
        let contentView = self.glassView.contentView
        contentView.addSubview(self.barView)
        contentView.addSubview(self.listView)
        
        for actionView in self.barActionViews {
            actionView.dismiss = self.dismiss
            self.barView.addSubview(actionView)
        }
        for _ in 0 ..< max(0, self.barActionViews.count - 1) {
            let separatorView = UIView()
            separatorView.isUserInteractionEnabled = false
            separatorView.backgroundColor = color.withAlphaComponent(0.12)
            self.separatorViews.append(separatorView)
            self.barView.addSubview(separatorView)
        }
        
        self.moreBackgroundView.isUserInteractionEnabled = false
        self.moreBackgroundView.backgroundColor = color.withAlphaComponent(0.1)
        self.moreButton.addSubview(self.moreBackgroundView)
        self.moreIconView.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14.0, weight: .semibold))?.withRenderingMode(.alwaysTemplate)
        self.moreIconView.tintColor = color
        self.moreIconView.contentMode = .center
        self.moreButton.addSubview(self.moreIconView)
        self.moreButton.accessibilityLabel = "…"
        self.moreButton.highligthedChanged = { [weak self] highlighted in
            self?.moreBackgroundView.alpha = highlighted ? 0.5 : 1.0
        }
        self.moreButton.addTarget(self, action: #selector(self.morePressed), for: .touchUpInside)
        self.barView.addSubview(self.moreButton)
        
        self.listView.contentInsetAdjustmentBehavior = .never
        self.listView.showsVerticalScrollIndicator = false
        self.listView.alwaysBounceVertical = false
        self.listView.delaysContentTouches = false
        self.listView.alpha = 0.0
        for actionView in self.listActionViews {
            actionView.dismiss = self.dismiss
            self.listView.addSubview(actionView)
        }
    }
    
    @objc private func morePressed() {
        guard !self.isExpanded, let validLayout = self.validLayout else {
            return
        }
        self.isExpanded = true
        self.updateLayout(validLayout, transition: .spring(duration: 0.4))
    }
    
    func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        self.updateLayout(layout, transition: .immediate)
    }
    
    private func updateLayout(_ layout: ContainerViewLayout, transition: ComponentTransition) {
        self.validLayout = layout
        guard !self.barActionViews.isEmpty else {
            return
        }
        
        let sideInset: CGFloat = 12.0
        let barEdgeInset: CGFloat = 4.0
        let maxBarWidth = layout.size.width - sideInset * 2.0
        
        // The bar: the actions that fit, with the chevron after them if there are more.
        let sizes = self.barActionViews.map { $0.measure(maxWidth: maxBarWidth - barEdgeInset * 2.0) }
        let barHeight = sizes.reduce(44.0, { max($0, $1.height) })
        let moreDiameter: CGFloat = 36.0
        var visibleCount = sizes.count
        if sizes.reduce(0.0, { $0 + $1.width }) + barEdgeInset * 2.0 > maxBarWidth {
            var width = barEdgeInset * 2.0 + moreDiameter
            visibleCount = 0
            for size in sizes {
                if visibleCount != 0 && width + size.width > maxBarWidth {
                    break
                }
                width += size.width
                visibleCount += 1
            }
        }
        let showsMore = visibleCount < sizes.count
        
        var barX = barEdgeInset
        for i in 0 ..< self.barActionViews.count {
            let actionView = self.barActionViews[i]
            actionView.isHidden = i >= visibleCount
            if i < visibleCount {
                var width = sizes[i].width
                if showsMore {
                    width = min(width, maxBarWidth - barEdgeInset - moreDiameter - barX)
                }
                actionView.frame = CGRect(x: barX, y: 0.0, width: width, height: barHeight)
                barX += width
            }
            if i < self.separatorViews.count {
                self.separatorViews[i].isHidden = i >= visibleCount - 1
                self.separatorViews[i].frame = CGRect(x: barX - UIScreenPixel, y: floor((barHeight - 20.0) * 0.5), width: 1.0, height: 20.0)
            }
        }
        self.moreButton.isHidden = !showsMore
        if showsMore {
            self.moreButton.frame = CGRect(x: barX, y: 0.0, width: moreDiameter + barEdgeInset, height: barHeight)
            self.moreBackgroundView.frame = CGRect(x: 0.0, y: floor((barHeight - moreDiameter) * 0.5), width: moreDiameter, height: moreDiameter)
            self.moreBackgroundView.layer.cornerRadius = moreDiameter * 0.5
            self.moreIconView.frame = self.moreBackgroundView.frame
            barX += moreDiameter
        }
        let barSize = CGSize(width: barX + barEdgeInset, height: barHeight)
        
        // The list the chevron opens.
        let listWidth = min(250.0, maxBarWidth)
        let listInset: CGFloat = 10.0
        var listHeight = listInset
        for actionView in self.listActionViews {
            let size = actionView.measure(maxWidth: listWidth)
            actionView.frame = CGRect(origin: CGPoint(x: 0.0, y: listHeight), size: size)
            listHeight += size.height
        }
        listHeight += listInset
        
        let sourceRect: CGRect = self.sourceRect ?? CGRect(origin: CGPoint(x: layout.size.width / 2.0, y: layout.size.height / 2.0), size: CGSize())
        let containerRect: CGRect = self.containerRect ?? CGRect(origin: CGPoint(), size: layout.size)
        let insets = layout.insets(options: [.statusBar, .input])
        let minY = containerRect.minY + insets.top
        let maxY = containerRect.maxY - insets.bottom
        let sourceSpacing: CGFloat = 5.0
        
        func frame(size: CGSize) -> (frame: CGRect, isAbove: Bool) {
            let isAbove = sourceRect.minY - sourceSpacing - size.height > minY
            let y: CGFloat
            if isAbove {
                y = sourceRect.minY - sourceSpacing - size.height
            } else {
                y = max(minY, min(maxY - size.height, sourceRect.maxY + sourceSpacing))
            }
            // iPhone Duo: clear of a side strip's corner block (the status corner) that reaches into the menu's band.
            // Beside the rest of the strip the menu keeps the screen margins, as the content it points at (the input
            // panel beside a free corner) runs into the strip there. Without a strip both are 0.
            let menuBandInsets = layout.sideInsets(forBandFrom: y, to: y + size.height)
            let cornerBlockInsetLeft: CGFloat = layout.sideStrip(edge: .left) != nil ? menuBandInsets.left : 0.0
            let cornerBlockInsetRight: CGFloat = layout.sideStrip(edge: .right) != nil ? menuBandInsets.right : 0.0
            let wantedX = self.centerHorizontally ? sourceRect.midX - size.width / 2.0 : max(sourceRect.minX + 8.0, sourceRect.midX - size.width / 2.0)
            let x = floor(max(sideInset + cornerBlockInsetLeft, min(wantedX, layout.size.width - cornerBlockInsetRight - size.width - sideInset)))
            return (CGRect(origin: CGPoint(x: x, y: floor(y)), size: size), isAbove)
        }
        
        let bar = frame(size: barSize)
        var glassFrame = bar.frame
        var cornerRadius = barSize.height * 0.5
        if self.isExpanded {
            // From the chevron's end of the bar, away from the selection.
            let height = min(listHeight, maxY - minY)
            let list = frame(size: CGSize(width: listWidth, height: height))
            glassFrame = list.frame
            glassFrame.origin.x = max(sideInset, bar.frame.maxX - listWidth)
            cornerRadius = 34.0
        }
        self.glassView.layer.anchorPoint = CGPoint(x: 0.5, y: bar.isAbove ? 1.0 : 0.0)
        let anchorY = bar.isAbove ? glassFrame.maxY : glassFrame.minY
        transition.setPosition(view: self.glassView, position: CGPoint(x: glassFrame.midX, y: anchorY))
        transition.setBounds(view: self.glassView, bounds: CGRect(origin: CGPoint(), size: glassFrame.size))
        self.glassView.update(size: glassFrame.size, cornerRadius: cornerRadius, isDark: self.isDark, tintColor: GlassBackgroundView.TintColor(kind: .custom(style: .default, color: self.isDark ? UIColor(rgb: 0x2c2c2e, alpha: 0.6) : UIColor(rgb: 0xffffff, alpha: 0.6))), isInteractive: true, transition: transition)
        
        // The bar keeps its place on the screen while the glass grows out of it.
        transition.setFrame(view: self.barView, frame: CGRect(origin: CGPoint(x: bar.frame.minX - glassFrame.minX, y: bar.isAbove ? glassFrame.height - barSize.height : 0.0), size: barSize))
        self.barView.isUserInteractionEnabled = !self.isExpanded
        let listSize = CGSize(width: listWidth, height: self.isExpanded ? glassFrame.height : min(listHeight, maxY - minY))
        transition.setFrame(view: self.listView, frame: CGRect(origin: CGPoint(x: glassFrame.width - listSize.width, y: bar.isAbove ? glassFrame.height - listSize.height : 0.0), size: listSize))
        self.listView.contentSize = CGSize(width: listWidth, height: listHeight)
        self.listView.isScrollEnabled = listHeight > listSize.height
        self.listView.isUserInteractionEnabled = self.isExpanded
        self.listView.accessibilityElementsHidden = !self.isExpanded
        self.barView.accessibilityElementsHidden = self.isExpanded
        let alphaTransition: ComponentTransition = transition.animation.isImmediate ? .immediate : .easeInOut(duration: 0.2)
        alphaTransition.setAlpha(view: self.barView, alpha: self.isExpanded ? 0.0 : 1.0)
        alphaTransition.setAlpha(view: self.listView, alpha: self.isExpanded ? 1.0 : 0.0)
    }
    
    func animateIn(bounce: Bool) {
        self.glassView.layer.animateSpring(from: NSNumber(value: Float(bounce ? 0.4 : 0.85)), to: NSNumber(value: Float(1.0)), keyPath: "transform.scale", duration: 0.4)
        self.glassView.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.12)
        
        self.feedback?.impact(.light)
    }
    
    func animateOut(bounce: Bool, completion: @escaping () -> Void) {
        self.glassView.layer.animateScale(from: 1.0, to: 0.9, duration: 0.18, removeOnCompletion: false)
        self.glassView.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.18, removeOnCompletion: false, completion: { _ in
            completion()
        })
    }
    
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let event, event.type == .touches || event.type == .presses, !self.glassView.frame.contains(point) {
            if self.dismissOnTap(self.view, point) {
                self.dismiss()
                return self.catchTapsOutside ? self.view : nil
            }
            if !self.dismissedByTouchOutside {
                self.dismissedByTouchOutside = true
                self.dismiss()
            }
            return self.catchTapsOutside ? self.view : nil
        }
        return super.hitTest(point, with: event)
    }
}
