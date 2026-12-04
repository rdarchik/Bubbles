import Foundation
import UIKit

/// Bubbles: Messages' "Send with Effect" — a column of named effects beside the message, each with a round selector,
/// under a title. The effects themselves are Telegram's message effects, so the other side sees them too.
final class BubblesEffectListView: UIView {
    struct Item: Equatable {
        let id: Int64
        let emoji: String
        let title: String
    }

    private let titleLabel = UILabel()
    private var rowViews: [UIView] = []
    private var items: [Item] = []
    var selected: ((Item) -> Void)?

    static let rowHeight: CGFloat = 44.0
    static let rowSpacing: CGFloat = 8.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.titleLabel.textAlignment = .center
        self.addSubview(self.titleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for row in self.rowViews where row.frame.contains(point) {
            return row
        }
        return nil
    }

    /// Lays the title out at `titleY` and the rows bottom-up, right-aligned to `rightX`, ending at `bottomY`.
    func update(items: [Item], selectedId: Int64?, title: String, accentColor: UIColor, width: CGFloat, titleY: CGFloat, rightX: CGFloat, bottomY: CGFloat) {
        self.titleLabel.attributedText = NSAttributedString(string: title, attributes: [.font: UIFont.systemFont(ofSize: 15.0, weight: .semibold), .foregroundColor: UIColor.white.withAlphaComponent(0.8)])
        self.titleLabel.frame = CGRect(x: 0.0, y: titleY, width: width, height: 20.0)

        if items != self.items {
            self.items = items
            for row in self.rowViews {
                row.removeFromSuperview()
            }
            self.rowViews = items.map { _ in
                let row = UIView()
                row.layer.cornerRadius = BubblesEffectListView.rowHeight / 2.0
                row.backgroundColor = UIColor(white: 1.0, alpha: 0.12)
                let label = UILabel()
                label.tag = 1
                row.addSubview(label)
                let circle = UIView()
                circle.tag = 2
                circle.layer.cornerRadius = 11.0
                row.addSubview(circle)
                let check = UILabel()
                check.tag = 3
                check.textAlignment = .center
                circle.addSubview(check)
                row.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.rowTapped(_:))))
                self.addSubview(row)
                return row
            }
        }

        var y = bottomY
        for (index, item) in items.enumerated().reversed() {
            let row = self.rowViews[index]
            guard let label = row.viewWithTag(1) as? UILabel, let circle = row.viewWithTag(2), let check = circle.viewWithTag(3) as? UILabel else {
                continue
            }
            let isSelected = item.id == selectedId
            label.attributedText = NSAttributedString(string: "\(item.emoji)  \(item.title)", attributes: [.font: UIFont.systemFont(ofSize: 16.0, weight: .semibold), .foregroundColor: UIColor.white])
            let labelSize = label.sizeThatFits(CGSize(width: 240.0, height: 30.0))
            let rowWidth = ceil(labelSize.width) + 16.0 + 12.0 + 22.0 + 12.0
            y -= BubblesEffectListView.rowHeight
            row.frame = CGRect(x: rightX - rowWidth, y: y, width: rowWidth, height: BubblesEffectListView.rowHeight)
            label.frame = CGRect(x: 16.0, y: floor((BubblesEffectListView.rowHeight - labelSize.height) / 2.0), width: ceil(labelSize.width), height: ceil(labelSize.height))
            circle.frame = CGRect(x: rowWidth - 12.0 - 22.0, y: floor((BubblesEffectListView.rowHeight - 22.0) / 2.0), width: 22.0, height: 22.0)
            circle.layer.borderWidth = isSelected ? 0.0 : 1.5
            circle.layer.borderColor = UIColor.white.withAlphaComponent(0.5).cgColor
            circle.backgroundColor = isSelected ? accentColor : .clear
            check.attributedText = NSAttributedString(string: isSelected ? "✓" : "", attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: .bold), .foregroundColor: UIColor.white])
            check.frame = circle.bounds
            row.backgroundColor = isSelected ? UIColor(white: 1.0, alpha: 0.22) : UIColor(white: 1.0, alpha: 0.12)
            y -= BubblesEffectListView.rowSpacing
        }
    }

    @objc private func rowTapped(_ recognizer: UITapGestureRecognizer) {
        guard let view = recognizer.view, let index = self.rowViews.firstIndex(of: view), index < self.items.count else {
            return
        }
        self.selected?(self.items[index])
    }

    /// Messages' names for Telegram's free effects; others keep their emoji alone.
    static func title(emoticon: String, isRussian: Bool) -> String? {
        let key = emoticon.replacingOccurrences(of: "\u{FE0F}", with: "")
        switch key {
        case "🎉": return isRussian ? "Конфетти" : "Confetti"
        case "❤": return isRussian ? "Сердечки" : "Love"
        case "🔥": return isRussian ? "Огонь" : "Fire"
        case "👍": return isRussian ? "Лайк" : "Like"
        case "👎": return isRussian ? "Дизлайк" : "Dislike"
        case "💩": return isRussian ? "Какашка" : "Poop"
        default: return nil
        }
    }
}
