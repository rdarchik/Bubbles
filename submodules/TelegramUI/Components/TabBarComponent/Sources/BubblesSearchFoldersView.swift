import Foundation
import UIKit
import Display
import TelegramPresentationData
import ComponentFlow

/// Bubbles: where the folders of the open search field stand: each as wide as its title asks, and together at least the
/// field's whole width. The frames are the scroll content's.
func bubblesSearchFolderFrames(titleWidths: [CGFloat], size: CGSize, inset: CGFloat, titlePadding: CGFloat) -> [CGRect] {
    guard !titleWidths.isEmpty else {
        return []
    }
    let widths = titleWidths.map { ceil($0) + titlePadding * 2.0 }
    let extra = max(0.0, size.width - inset * 2.0 - widths.reduce(0.0, +)) / CGFloat(widths.count)
    var x = inset
    return widths.map { width in
        let frame = CGRect(x: x, y: inset, width: width + extra, height: size.height - inset * 2.0)
        x += width + extra
        return frame
    }
}

/// How far the folders scroll in one frame while the held finger is at the field's side; 0 away from both.
func bubblesSearchFolderAutoscroll(x: CGFloat, width: CGFloat, zone: CGFloat = 36.0, speed: CGFloat = 6.0) -> CGFloat {
    if x < zone {
        return -speed * min(1.0, (zone - x) / zone)
    } else if x > width - zone {
        return speed * min(1.0, (x - (width - zone)) / zone)
    }
    return 0.0
}

/// Bubbles: the folders the search field turns into while it is held: a row of titles inside the field's glass, the
/// open folder on a capsule that follows the finger.
final class BubblesSearchFoldersView: UIView {
    private final class FolderView: UIView {
        let folder: ViewController.TabBarSearchFolder
        let titleView: UIView
        let titleSize: CGSize
        private let action: () -> Void

        init(folder: ViewController.TabBarSearchFolder, color: UIColor, action: @escaping () -> Void) {
            self.folder = folder
            let title = folder.makeTitleView(color)
            self.titleView = title.view
            self.titleSize = title.size
            self.action = action
            super.init(frame: CGRect())
            self.titleView.isUserInteractionEnabled = false
            self.addSubview(self.titleView)
            self.isAccessibilityElement = true
            self.accessibilityLabel = folder.title
            self.accessibilityTraits = .button
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            self.titleView.frame = CGRect(origin: CGPoint(x: floorToScreenPixels((self.bounds.width - self.titleSize.width) * 0.5), y: floorToScreenPixels((self.bounds.height - self.titleSize.height) * 0.5)), size: self.titleSize)
        }

        override func accessibilityActivate() -> Bool {
            self.action()
            return true
        }
    }

    private let scrollView: UIScrollView
    private let selectionView: UIView
    private var folderViews: [FolderView] = []
    private let selected: (ViewController.TabBarSearchFolder) -> Void
    private let haptic = HapticFeedback()

    private var selectedIndex: Int
    private var dragPoint: CGPoint?
    private var autoscrollLink: SharedDisplayLinkDriver.Link?

    init(folders: [ViewController.TabBarSearchFolder], theme: PresentationTheme, color: UIColor, selected: @escaping (ViewController.TabBarSearchFolder) -> Void) {
        self.selected = selected
        self.selectedIndex = folders.firstIndex(where: { $0.isSelected }) ?? 0
        self.scrollView = UIScrollView()
        self.selectionView = UIView()
        super.init(frame: CGRect())

        // The field lies over the chat list: a swipe along the folders must not switch the folder's page under it.
        self.disablesInteractiveTransitionGestureRecognizer = true
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.scrollsToTop = false
        self.scrollView.alwaysBounceHorizontal = false
        self.addSubview(self.scrollView)

        self.selectionView.backgroundColor = theme.overallDarkAppearance ? UIColor(white: 1.0, alpha: 0.16) : UIColor(white: 0.0, alpha: 0.08)
        self.selectionView.isUserInteractionEnabled = false
        self.scrollView.addSubview(self.selectionView)

        for (index, folder) in folders.enumerated() {
            let folderView = FolderView(folder: folder, color: color, action: { [weak self] in
                self?.pick(index)
            })
            self.folderViews.append(folderView)
            self.scrollView.addSubview(folderView)
        }
        self.updateAccessibility()
        self.scrollView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.onTap(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(size: CGSize) {
        guard self.scrollView.frame.size != size else {
            return
        }
        self.scrollView.frame = CGRect(origin: CGPoint(), size: size)
        let frames = bubblesSearchFolderFrames(titleWidths: self.folderViews.map { $0.titleSize.width }, size: size, inset: 4.0, titlePadding: 14.0)
        for (folderView, frame) in zip(self.folderViews, frames) {
            folderView.frame = frame
        }
        self.scrollView.contentSize = CGSize(width: (frames.last?.maxX ?? 0.0) + 4.0, height: size.height)
        self.placeSelection(transition: .immediate)
        self.scrollToSelection(animated: false)
    }

    /// The field's whole capsule draws in to the open folder, and the titles come up out of a blur.
    func animateIn(size: CGSize) {
        let target = self.selectionView.frame
        self.selectionView.frame = CGRect(origin: CGPoint(x: self.scrollView.contentOffset.x + 4.0, y: 4.0), size: CGSize(width: size.width - 8.0, height: size.height - 8.0))
        self.selectionView.alpha = 0.0
        ComponentTransition.easeInOut(duration: 0.15).setAlpha(view: self.selectionView, alpha: 1.0)
        ComponentTransition.spring(duration: 0.45).setFrame(view: self.selectionView, frame: target)

        for folderView in self.folderViews {
            folderView.alpha = 0.0
            ComponentTransition.immediate.setScale(view: folderView, scale: 0.8)
            ComponentTransition.immediate.setBlur(layer: folderView.layer, radius: 8.0)
            ComponentTransition.easeInOut(duration: 0.25).setAlpha(view: folderView, alpha: 1.0)
            ComponentTransition.easeInOut(duration: 0.25).setBlur(layer: folderView.layer, radius: 0.0)
            ComponentTransition.spring(duration: 0.45).setScale(view: folderView, scale: 1.0)
        }
    }

    func animateOut(completion: @escaping () -> Void) {
        self.endDrag()
        self.isUserInteractionEnabled = false
        for folderView in self.folderViews {
            ComponentTransition.easeInOut(duration: 0.2).setBlur(layer: folderView.layer, radius: 8.0)
        }
        ComponentTransition.easeInOut(duration: 0.2).setAlpha(view: self, alpha: 0.0, completion: { _ in
            completion()
        })
    }

    /// The finger that opened the folders moved on over them; `point` is in this view.
    func drag(to point: CGPoint) {
        self.dragPoint = point
        self.highlightDragged()
        if bubblesSearchFolderAutoscroll(x: point.x, width: self.bounds.width) == 0.0 {
            self.autoscrollLink = nil
        } else if self.autoscrollLink == nil {
            self.autoscrollLink = SharedDisplayLinkDriver.shared.add { [weak self] _ in
                self?.autoscroll()
            }
        }
    }

    private func endDrag() {
        self.dragPoint = nil
        self.autoscrollLink = nil
    }

    /// The finger lifted over the folders: the one under it opens.
    func finishDrag() {
        self.endDrag()
        self.pick(self.selectedIndex)
    }

    private func autoscroll() {
        guard let dragPoint = self.dragPoint else {
            return
        }
        let maxOffset = max(0.0, self.scrollView.contentSize.width - self.scrollView.bounds.width)
        let offset = self.scrollView.contentOffset.x + bubblesSearchFolderAutoscroll(x: dragPoint.x, width: self.bounds.width)
        self.scrollView.contentOffset = CGPoint(x: max(0.0, min(maxOffset, offset)), y: 0.0)
        self.highlightDragged()
    }

    private func highlightDragged() {
        guard let dragPoint = self.dragPoint, let index = self.index(atX: dragPoint.x + self.scrollView.contentOffset.x), index != self.selectedIndex else {
            return
        }
        self.haptic.tap()
        self.selectedIndex = index
        self.placeSelection(transition: .spring(duration: 0.35))
    }

    private func index(atX x: CGFloat) -> Int? {
        guard !self.folderViews.isEmpty else {
            return nil
        }
        return self.folderViews.firstIndex(where: { x < $0.frame.maxX }) ?? (self.folderViews.count - 1)
    }

    private func placeSelection(transition: ComponentTransition) {
        guard self.folderViews.indices.contains(self.selectedIndex) else {
            return
        }
        // Not `frame`: a title still growing in is scaled.
        let folderView = self.folderViews[self.selectedIndex]
        let frame = CGRect(x: folderView.center.x - folderView.bounds.width * 0.5, y: folderView.center.y - folderView.bounds.height * 0.5, width: folderView.bounds.width, height: folderView.bounds.height)
        self.selectionView.layer.cornerRadius = frame.height * 0.5
        transition.setFrame(view: self.selectionView, frame: frame)
        self.updateAccessibility()
    }

    private func scrollToSelection(animated: Bool) {
        guard self.folderViews.indices.contains(self.selectedIndex) else {
            return
        }
        let maxOffset = max(0.0, self.scrollView.contentSize.width - self.scrollView.bounds.width)
        let offset = self.folderViews[self.selectedIndex].center.x - self.scrollView.bounds.width * 0.5
        self.scrollView.setContentOffset(CGPoint(x: max(0.0, min(maxOffset, offset)), y: 0.0), animated: animated)
    }

    private func updateAccessibility() {
        for (index, folderView) in self.folderViews.enumerated() {
            folderView.accessibilityTraits = index == self.selectedIndex ? [.button, .selected] : .button
        }
    }

    private func pick(_ index: Int) {
        guard self.folderViews.indices.contains(index) else {
            return
        }
        if index != self.selectedIndex {
            self.haptic.tap()
            self.selectedIndex = index
            self.placeSelection(transition: .spring(duration: 0.35))
            self.scrollToSelection(animated: true)
        }
        self.selected(self.folderViews[index].folder)
    }

    @objc private func onTap(_ recognizer: UITapGestureRecognizer) {
        if case .ended = recognizer.state, let index = self.index(atX: recognizer.location(in: self.scrollView).x) {
            self.pick(index)
        }
    }
}

/// Tells of a touch that begins outside a view, and never takes it: the touch does what it would do anyway.
final class BubblesOutsideTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var insideView: UIView?
    private let touchedOutside: () -> Void

    init(insideView: UIView, touchedOutside: @escaping () -> Void) {
        self.insideView = insideView
        self.touchedOutside = touchedOutside
        super.init(target: nil, action: nil)
        self.cancelsTouchesInView = false
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
        self.delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        if let insideView = self.insideView, touches.contains(where: { !insideView.bounds.contains($0.location(in: insideView)) }) {
            self.touchedOutside()
        }
        self.state = .failed
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
}
