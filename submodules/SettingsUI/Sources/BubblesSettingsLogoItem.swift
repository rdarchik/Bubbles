import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI

/// The top of Settings ▸ Bubbles: the logo with the app's name and version under it, on the page itself.
final class BubblesSettingsLogoItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let title: String
    let version: String
    let sectionId: ItemListSectionId
    let isAlwaysPlain: Bool = true

    init(presentationData: ItemListPresentationData, title: String, version: String, sectionId: ItemListSectionId) {
        self.presentationData = presentationData
        self.title = title
        self.version = version
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = BubblesSettingsLogoItemNode()
            let (layout, apply) = node.asyncLayout()(self, params)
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
            guard let nodeValue = node() as? BubblesSettingsLogoItemNode else {
                assertionFailure()
                return
            }
            let makeLayout = nodeValue.asyncLayout()
            async {
                let (layout, apply) = makeLayout(self, params)
                Queue.mainQueue().async {
                    completion(layout, { _ in
                        apply()
                    })
                }
            }
        }
    }
}

private final class BubblesSettingsLogoItemNode: ListViewItemNode {
    private static let logoSide: CGFloat = 84.0

    private let logoNode: ASImageNode
    private let titleNode: TextNode
    private let versionNode: TextNode
    private let activateArea: AccessibilityAreaNode

    init() {
        self.logoNode = ASImageNode()
        self.logoNode.displaysAsynchronously = false
        self.logoNode.isUserInteractionEnabled = false
        self.titleNode = TextNode()
        self.titleNode.isUserInteractionEnabled = false
        self.versionNode = TextNode()
        self.versionNode.isUserInteractionEnabled = false
        self.activateArea = AccessibilityAreaNode()
        self.activateArea.accessibilityTraits = .staticText

        super.init(layerBacked: false)

        self.addSubnode(self.logoNode)
        self.addSubnode(self.titleNode)
        self.addSubnode(self.versionNode)
        self.addSubnode(self.activateArea)
    }

    func asyncLayout() -> (_ item: BubblesSettingsLogoItem, _ params: ListViewItemLayoutParams) -> (ListViewItemNodeLayout, () -> Void) {
        let makeTitleLayout = TextNode.asyncLayout(self.titleNode)
        let makeVersionLayout = TextNode.asyncLayout(self.versionNode)

        return { [weak self] item, params in
            let theme = item.presentationData.theme
            let baseFontSize = item.presentationData.fontSize.itemListBaseFontSize
            let textSize = CGSize(width: params.width - params.leftInset - params.rightInset - 32.0, height: CGFloat.greatestFiniteMagnitude)
            let (titleLayout, titleApply) = makeTitleLayout(TextNodeLayoutArguments(attributedString: NSAttributedString(string: item.title, font: Font.semibold(floor(baseFontSize * 24.0 / 17.0)), textColor: theme.list.itemPrimaryTextColor), backgroundColor: nil, maximumNumberOfLines: 1, truncationType: .end, constrainedSize: textSize, alignment: .center, cutout: nil, insets: UIEdgeInsets()))
            let (versionLayout, versionApply) = makeVersionLayout(TextNodeLayoutArguments(attributedString: NSAttributedString(string: item.version, font: Font.regular(floor(baseFontSize * 15.0 / 17.0)), textColor: theme.list.itemSecondaryTextColor), backgroundColor: nil, maximumNumberOfLines: 1, truncationType: .end, constrainedSize: textSize, alignment: .center, cutout: nil, insets: UIEdgeInsets()))

            let logoSide = BubblesSettingsLogoItemNode.logoSide
            let logoY: CGFloat = 12.0
            let titleY = logoY + logoSide + 14.0
            let versionY = titleY + titleLayout.size.height + 4.0
            let contentSize = CGSize(width: params.width, height: versionY + versionLayout.size.height + 28.0)

            return (ListViewItemNodeLayout(contentSize: contentSize, insets: UIEdgeInsets()), {
                guard let self else {
                    return
                }
                let centerX = params.leftInset + (params.width - params.leftInset - params.rightInset) * 0.5
                if self.logoNode.image == nil {
                    self.logoNode.image = PresentationResourcesSettings.bubblesIcon(side: logoSide)
                }
                self.logoNode.frame = CGRect(x: floor(centerX - logoSide * 0.5), y: logoY, width: logoSide, height: logoSide)
                let _ = titleApply()
                self.titleNode.frame = CGRect(origin: CGPoint(x: floor(centerX - titleLayout.size.width * 0.5), y: titleY), size: titleLayout.size)
                let _ = versionApply()
                self.versionNode.frame = CGRect(origin: CGPoint(x: floor(centerX - versionLayout.size.width * 0.5), y: versionY), size: versionLayout.size)
                self.activateArea.frame = CGRect(origin: CGPoint(), size: contentSize)
                self.activateArea.accessibilityLabel = "\(item.title), \(item.version)"
            })
        }
    }

    override func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.3)
    }

    override func animateRemoved(_ currentTimestamp: Double, duration: Double) {
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
    }
}
