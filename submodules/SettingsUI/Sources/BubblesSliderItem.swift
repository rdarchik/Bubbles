import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils

/// Bubbles: a continuous slider row (Settings ▸ Bubbles), as the system's own sliders in iOS 26/27 Settings: a label at
/// each end, the current value between them, and the system `UISlider`, whose thumb is Liquid Glass there. The value
/// is 0…1. The row keeps its own state while dragged: `updated` is called on every change, and the list need not
/// re-render for it.
final class BubblesSliderItem: ListViewItem, ItemListItem {
    let theme: PresentationTheme
    let minimumLabel: String
    let maximumLabel: String
    let valueText: (Double) -> String
    let value: Double
    let preview: BubblesBlurPreviewTexts?
    let sectionId: ItemListSectionId
    let updated: (Double) -> Void

    init(theme: PresentationTheme, minimumLabel: String, maximumLabel: String, valueText: @escaping (Double) -> String, value: Double, preview: BubblesBlurPreviewTexts? = nil, sectionId: ItemListSectionId, updated: @escaping (Double) -> Void) {
        self.preview = preview
        self.theme = theme
        self.minimumLabel = minimumLabel
        self.maximumLabel = maximumLabel
        self.valueText = valueText
        self.value = value
        self.sectionId = sectionId
        self.updated = updated
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = BubblesSliderItemNode()
            let (layout, apply) = node.asyncLayout()(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))

            node.contentSize = layout.contentSize
            node.insets = layout.insets

            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in apply() })
                })
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            if let nodeValue = node() as? BubblesSliderItemNode {
                let makeLayout = nodeValue.asyncLayout()

                async {
                    let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
                    Queue.mainQueue().async {
                        completion(layout, { _ in
                            apply()
                        })
                    }
                }
            }
        }
    }
}

private final class BubblesSliderItemNode: ListViewItemNode {
    private let backgroundNode: ASDisplayNode
    private let topStripeNode: ASDisplayNode
    private let bottomStripeNode: ASDisplayNode
    private let maskNode: ASImageNode

    private var minimumLabel: UILabel?
    private var maximumLabel: UILabel?
    private var valueLabel: UILabel?
    private var sliderView: UISlider?
    private var previewView: BubblesBlurPreviewView?
    private let feedback = UISelectionFeedbackGenerator()
    private var lastValue: Double?

    private var item: BubblesSliderItem?
    private var layoutParams: ListViewItemLayoutParams?

    init() {
        self.backgroundNode = ASDisplayNode()
        self.backgroundNode.isLayerBacked = true

        self.topStripeNode = ASDisplayNode()
        self.topStripeNode.isLayerBacked = true

        self.bottomStripeNode = ASDisplayNode()
        self.bottomStripeNode.isLayerBacked = true

        self.maskNode = ASImageNode()

        super.init(layerBacked: false)
    }

    override func didLoad() {
        super.didLoad()

        let makeLabel: () -> UILabel = {
            let label = UILabel()
            label.font = Font.regular(13.0)
            label.isUserInteractionEnabled = false
            return label
        }
        let minimumLabel = makeLabel()
        let maximumLabel = makeLabel()
        let valueLabel = makeLabel()
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 13.0, weight: .semibold)
        valueLabel.textAlignment = .center
        maximumLabel.textAlignment = .right
        self.view.addSubview(minimumLabel)
        self.view.addSubview(maximumLabel)
        self.view.addSubview(valueLabel)
        self.minimumLabel = minimumLabel
        self.maximumLabel = maximumLabel
        self.valueLabel = valueLabel

        let previewView = BubblesBlurPreviewView()
        self.view.addSubview(previewView)
        self.previewView = previewView

        let sliderView = UISlider()
        sliderView.minimumValue = 0.0
        sliderView.maximumValue = 1.0
        sliderView.isContinuous = true
        // A drag along the slider must not start the back swipe: the old stepped slider had the same flag.
        sliderView.disablesInteractiveTransitionGestureRecognizer = true
        sliderView.disablesInteractiveTransitionGestureRecognizerNow = {
            return true
        }
        sliderView.addTarget(self, action: #selector(self.sliderValueChanged), for: .valueChanged)
        sliderView.addTarget(self, action: #selector(self.sliderTouchDown), for: .touchDown)
        self.view.addSubview(sliderView)
        self.sliderView = sliderView

        if let item = self.item {
            self.apply(item: item, themeUpdated: true, valueUpdated: true)
        }
        if let params = self.layoutParams {
            self.layoutSubviewsFor(params: params)
        }
    }

    private func apply(item: BubblesSliderItem, themeUpdated: Bool, valueUpdated: Bool) {
        guard let sliderView = self.sliderView else {
            return
        }
        if themeUpdated {
            self.minimumLabel?.textColor = item.theme.list.itemSecondaryTextColor
            self.maximumLabel?.textColor = item.theme.list.itemSecondaryTextColor
            self.valueLabel?.textColor = item.theme.list.itemPrimaryTextColor
            sliderView.minimumTrackTintColor = item.theme.list.itemAccentColor
            sliderView.maximumTrackTintColor = item.theme.list.itemSwitchColors.frameColor
        }
        self.minimumLabel?.text = item.minimumLabel
        self.maximumLabel?.text = item.maximumLabel
        // The slider holds the value while it is dragged; the list only resets it when the stored value changed.
        if valueUpdated && !sliderView.isTracking {
            sliderView.value = Float(item.value)
            self.lastValue = item.value
        }
        self.valueLabel?.text = item.valueText(Double(sliderView.value))
        if let preview = item.preview, let previewView = self.previewView {
            previewView.isHidden = false
            previewView.update(theme: item.theme, texts: preview, fraction: CGFloat(sliderView.value))
        } else {
            self.previewView?.isHidden = true
        }
    }

    private func layoutSubviewsFor(params: ListViewItemLayoutParams) {
        let sideInset: CGFloat = params.leftInset + 20.0
        let width = params.width - sideInset - params.rightInset - 20.0
        let labelWidth = floor(width / 3.0)
        var y: CGFloat = 14.0
        if let item = self.item, item.preview != nil {
            let previewInset = params.leftInset + 14.0
            self.previewView?.frame = CGRect(x: previewInset, y: 14.0, width: params.width - previewInset - params.rightInset - 14.0, height: bubblesBlurPreviewHeight)
            y += bubblesBlurPreviewHeight + 14.0
        }
        self.minimumLabel?.frame = CGRect(x: sideInset, y: y, width: labelWidth, height: 18.0)
        self.valueLabel?.frame = CGRect(x: sideInset + labelWidth, y: y, width: width - labelWidth * 2.0, height: 18.0)
        self.maximumLabel?.frame = CGRect(x: sideInset + width - labelWidth, y: y, width: labelWidth, height: 18.0)
        self.sliderView?.frame = CGRect(x: sideInset, y: y + 24.0, width: width, height: 36.0)
    }

    func asyncLayout() -> (_ item: BubblesSliderItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        let currentItem = self.item

        return { [weak self] item, params, neighbors in
            let themeUpdated = currentItem?.theme !== item.theme
            let valueUpdated = currentItem == nil || currentItem?.value != item.value

            let separatorHeight = UIScreenPixel
            let contentSize = CGSize(width: params.width, height: 86.0 + (item.preview != nil ? bubblesBlurPreviewHeight + 14.0 : 0.0))
            let insets = itemListNeighborsGroupedInsets(neighbors, params)

            let layout = ListViewItemNodeLayout(contentSize: contentSize, insets: insets)
            let layoutSize = layout.size

            return (layout, { [weak self] in
                guard let strongSelf = self else {
                    return
                }
                strongSelf.item = item
                strongSelf.layoutParams = params

                strongSelf.backgroundNode.backgroundColor = item.theme.list.itemBlocksBackgroundColor
                strongSelf.topStripeNode.backgroundColor = item.theme.list.itemBlocksSeparatorColor
                strongSelf.bottomStripeNode.backgroundColor = item.theme.list.itemBlocksSeparatorColor

                if strongSelf.backgroundNode.supernode == nil {
                    strongSelf.insertSubnode(strongSelf.backgroundNode, at: 0)
                }
                if strongSelf.topStripeNode.supernode == nil {
                    strongSelf.insertSubnode(strongSelf.topStripeNode, at: 1)
                }
                if strongSelf.bottomStripeNode.supernode == nil {
                    strongSelf.insertSubnode(strongSelf.bottomStripeNode, at: 2)
                }
                if strongSelf.maskNode.supernode == nil {
                    strongSelf.insertSubnode(strongSelf.maskNode, at: 3)
                }

                let hasCorners = itemListHasRoundedBlockLayout(params)
                var hasTopCorners = false
                var hasBottomCorners = false
                switch neighbors.top {
                case .sameSection(false):
                    strongSelf.topStripeNode.isHidden = true
                default:
                    hasTopCorners = true
                    strongSelf.topStripeNode.isHidden = hasCorners
                }
                let bottomStripeOffset: CGFloat
                switch neighbors.bottom {
                case .sameSection(false):
                    bottomStripeOffset = -separatorHeight
                    strongSelf.bottomStripeNode.isHidden = false
                default:
                    bottomStripeOffset = 0.0
                    hasBottomCorners = true
                    strongSelf.bottomStripeNode.isHidden = hasCorners
                }

                strongSelf.maskNode.image = hasCorners ? PresentationResourcesItemList.cornersImage(item.theme, top: hasTopCorners, bottom: hasBottomCorners, glass: true) : nil

                strongSelf.backgroundNode.frame = CGRect(origin: CGPoint(x: 0.0, y: -min(insets.top, separatorHeight)), size: CGSize(width: params.width, height: contentSize.height + min(insets.top, separatorHeight) + min(insets.bottom, separatorHeight)))
                strongSelf.maskNode.frame = strongSelf.backgroundNode.frame.inset(by: UIEdgeInsets(top: 0.0, left: params.leftInset, bottom: 0.0, right: params.rightInset))
                strongSelf.topStripeNode.frame = CGRect(origin: CGPoint(x: 0.0, y: -min(insets.top, separatorHeight)), size: CGSize(width: layoutSize.width, height: separatorHeight))
                strongSelf.bottomStripeNode.frame = CGRect(origin: CGPoint(x: 0.0, y: contentSize.height + bottomStripeOffset), size: CGSize(width: layoutSize.width, height: separatorHeight))

                strongSelf.apply(item: item, themeUpdated: themeUpdated, valueUpdated: valueUpdated)
                strongSelf.layoutSubviewsFor(params: params)
            })
        }
    }

    override func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.4)
    }

    override func animateRemoved(_ currentTimestamp: Double, duration: Double) {
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
    }

    @objc private func sliderTouchDown() {
        self.feedback.prepare()
    }

    @objc private func sliderValueChanged() {
        guard let sliderView = self.sliderView, let item = self.item else {
            return
        }
        // Whole percents: fine enough to tune by eye, and the label never flickers between two renderings of one value.
        let value = (Double(sliderView.value) * 100.0).rounded() / 100.0
        if value == self.lastValue {
            return
        }
        // A tick at both ends, as the system sliders give.
        if (value == 0.0 || value == 1.0) && self.lastValue != nil {
            self.feedback.selectionChanged()
        }
        self.lastValue = value
        self.valueLabel?.text = item.valueText(value)
        if let preview = item.preview {
            self.previewView?.update(theme: item.theme, texts: preview, fraction: CGFloat(value))
        }
        item.updated(value)
    }
}

/// The texts of the menu blur preview: a few messages behind, the held one and its menu's actions.
struct BubblesBlurPreviewTexts: Equatable {
    var background: [String]
    var held: String
    var actions: [String]
}

private let bubblesBlurPreviewHeight: CGFloat = 176.0

/// A small chat as the message menu shows it: the messages behind are dimmed and blurred exactly as the real menu does
/// (`ContextSourceContainer`: the same dim colour, the same blur effect at the same fraction), the held message and
/// its menu stay sharp on top.
private final class BubblesBlurPreviewView: UIView {
    private let backgroundBubbles: [(UIView, UILabel)]
    private let dimView = UIView()
    private let blurView = BubblesPreviewFractionBlurView()
    private let heldBubble = UIView()
    private let heldLabel = UILabel()
    private let menuView = UIView()
    private var menuLabels: [UILabel] = []
    private var menuSeparators: [UIView] = []

    private var theme: PresentationTheme?
    private var texts: BubblesBlurPreviewTexts?

    override init(frame: CGRect) {
        var backgroundBubbles: [(UIView, UILabel)] = []
        for _ in 0 ..< 4 {
            let bubble = UIView()
            bubble.layer.cornerRadius = 16.0
            bubble.layer.cornerCurve = .continuous
            let label = UILabel()
            label.font = Font.regular(15.0)
            bubble.addSubview(label)
            backgroundBubbles.append((bubble, label))
        }
        self.backgroundBubbles = backgroundBubbles

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.layer.cornerRadius = 18.0
        self.layer.cornerCurve = .continuous

        for (bubble, _) in backgroundBubbles {
            self.addSubview(bubble)
        }
        self.addSubview(self.dimView)
        self.addSubview(self.blurView)

        self.heldBubble.layer.cornerRadius = 16.0
        self.heldBubble.layer.cornerCurve = .continuous
        self.heldLabel.font = Font.regular(15.0)
        self.heldBubble.addSubview(self.heldLabel)
        self.addSubview(self.heldBubble)

        self.menuView.layer.cornerRadius = 14.0
        self.menuView.layer.cornerCurve = .continuous
        self.menuView.clipsToBounds = true
        self.addSubview(self.menuView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(theme: PresentationTheme, texts: BubblesBlurPreviewTexts, fraction: CGFloat) {
        if self.theme !== theme || self.texts != texts {
            self.theme = theme
            self.texts = texts

            let incoming = theme.chat.message.incoming
            let outgoing = theme.chat.message.outgoing
            self.backgroundColor = theme.list.plainBackgroundColor
            for i in 0 ..< self.backgroundBubbles.count {
                let (bubble, label) = self.backgroundBubbles[i]
                let colors = i % 2 == 1 ? outgoing : incoming
                bubble.backgroundColor = colors.bubble.withoutWallpaper.fill.first ?? .gray
                label.textColor = colors.primaryTextColor
                label.text = i < texts.background.count ? texts.background[i] : ""
                bubble.isHidden = i >= texts.background.count
            }
            self.heldBubble.backgroundColor = incoming.bubble.withoutWallpaper.fill.first ?? .gray
            self.heldLabel.textColor = incoming.primaryTextColor
            self.heldLabel.text = texts.held

            // `bubblesContextDimColor` in ContextControllerImpl.
            self.dimView.backgroundColor = theme.overallDarkAppearance ? UIColor(white: 0.0, alpha: 0.55) : UIColor(white: 0.0, alpha: 0.25)
            self.menuView.backgroundColor = theme.overallDarkAppearance ? UIColor(white: 0.17, alpha: 1.0) : UIColor(white: 0.98, alpha: 1.0)

            for label in self.menuLabels {
                label.removeFromSuperview()
            }
            for separator in self.menuSeparators {
                separator.removeFromSuperview()
            }
            self.menuLabels = texts.actions.map { text in
                let label = UILabel()
                label.font = Font.regular(15.0)
                label.textColor = theme.list.itemPrimaryTextColor
                label.text = text
                self.menuView.addSubview(label)
                return label
            }
            self.menuSeparators = (0 ..< max(0, texts.actions.count - 1)).map { _ in
                let separator = UIView()
                separator.backgroundColor = theme.list.itemBlocksSeparatorColor
                self.menuView.addSubview(separator)
                return separator
            }
            self.setNeedsLayout()
        }
        self.blurView.update(fraction: fraction, isDark: theme.overallDarkAppearance)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        let maxBubbleWidth = bounds.width * 0.7
        var y: CGFloat = 10.0
        for i in 0 ..< self.backgroundBubbles.count {
            let (bubble, label) = self.backgroundBubbles[i]
            let textSize = label.sizeThatFits(CGSize(width: maxBubbleWidth - 24.0, height: 20.0))
            let size = CGSize(width: min(maxBubbleWidth, ceil(textSize.width) + 24.0), height: 32.0)
            let x = i % 2 == 1 ? bounds.width - 10.0 - size.width : 10.0
            bubble.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            label.frame = CGRect(x: 12.0, y: 0.0, width: size.width - 24.0, height: size.height)
            y += size.height + 8.0
        }
        self.dimView.frame = bounds
        self.blurView.frame = bounds

        let heldTextSize = self.heldLabel.sizeThatFits(CGSize(width: maxBubbleWidth - 24.0, height: 20.0))
        let heldSize = CGSize(width: min(maxBubbleWidth, ceil(heldTextSize.width) + 24.0), height: 32.0)
        let menuRowHeight: CGFloat = 36.0
        let menuHeight = menuRowHeight * CGFloat(self.menuLabels.count)
        let heldY = floor((bounds.height - heldSize.height - 8.0 - menuHeight) / 2.0)
        self.heldBubble.frame = CGRect(origin: CGPoint(x: 22.0, y: heldY), size: heldSize)
        self.heldLabel.frame = CGRect(x: 12.0, y: 0.0, width: heldSize.width - 24.0, height: heldSize.height)

        let menuWidth: CGFloat = min(180.0, bounds.width - 44.0)
        self.menuView.frame = CGRect(x: 22.0, y: heldY + heldSize.height + 8.0, width: menuWidth, height: menuHeight)
        for i in 0 ..< self.menuLabels.count {
            self.menuLabels[i].frame = CGRect(x: 14.0, y: menuRowHeight * CGFloat(i), width: menuWidth - 28.0, height: menuRowHeight)
        }
        for i in 0 ..< self.menuSeparators.count {
            self.menuSeparators[i].frame = CGRect(x: 14.0, y: menuRowHeight * CGFloat(i + 1), width: menuWidth - 14.0, height: UIScreenPixel)
        }
    }
}

/// The menu's own blur (`BubblesFractionBlurView` in ContextControllerImpl): a paused animator holds the blur effect at
/// a fraction of its full strength.
private final class BubblesPreviewFractionBlurView: UIVisualEffectView {
    private var animator: UIViewPropertyAnimator?
    private var isDark: Bool?
    private var fraction: CGFloat = 0.0

    init() {
        super.init(effect: nil)
        self.isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.animator?.stopAnimation(true)
    }

    func update(fraction: CGFloat, isDark: Bool) {
        self.fraction = fraction
        if self.isDark != isDark || self.animator == nil {
            self.isDark = isDark
            self.resetAnimator()
        }
        self.animator?.fractionComplete = fraction
    }

    private func resetAnimator() {
        self.animator?.stopAnimation(true)
        self.effect = nil
        let style: UIBlurEffect.Style = (self.isDark ?? true) ? .dark : .light
        let animator = UIViewPropertyAnimator(duration: 1.0, curve: .linear, animations: { [weak self] in
            self?.effect = UIBlurEffect(style: style)
        })
        animator.pausesOnCompletion = true
        animator.pauseAnimation()
        animator.fractionComplete = self.fraction
        self.animator = animator
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // UIKit can finish or drop a paused animator while the view is out of a window.
        if self.window != nil {
            self.resetAnimator()
        }
    }
}
