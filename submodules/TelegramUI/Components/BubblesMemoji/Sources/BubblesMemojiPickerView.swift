import Foundation
import UIKit
import BubblesAvatarKit

/// The row of characters under the round preview: a "+" for a new Memoji, the user's own ones, then Apple's.
public final class BubblesMemojiPickerView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    public static let height: CGFloat = 60.0

    private enum Item {
        case create
        case character(BubblesMemojiCharacter)
    }

    public var selected: ((BubblesMemojiCharacter) -> Void)?
    public var createRequested: (() -> Void)?

    private let store: BubblesMemojiStore
    private let languageCode: String
    private let collectionView: UICollectionView
    private var animoji: [String] = []
    private var items: [Item] = []
    private var thumbnails: [String: UIImage] = [:]
    private var requestedThumbnails = Set<String>()

    public init(languageCode: String, store: BubblesMemojiStore = .shared) {
        self.languageCode = languageCode
        self.store = store
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 52.0, height: 52.0)
        layout.minimumLineSpacing = 8.0
        layout.sectionInset = UIEdgeInsets(top: 0.0, left: 16.0, bottom: 0.0, right: 16.0)
        self.collectionView = UICollectionView(frame: CGRect(), collectionViewLayout: layout)
        super.init(frame: CGRect())

        self.collectionView.backgroundColor = .clear
        self.collectionView.showsHorizontalScrollIndicator = false
        self.collectionView.alwaysBounceHorizontal = true
        self.collectionView.contentInsetAdjustmentBehavior = .never
        self.collectionView.dataSource = self
        self.collectionView.delegate = self
        self.collectionView.register(BubblesMemojiPickerCell.self, forCellWithReuseIdentifier: "cell")
        self.addSubview(self.collectionView)

        self.reload()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let names = BubblesAvatarKit.animojiNames()
            DispatchQueue.main.async {
                self?.animoji = names
                self?.reload()
                self?.scrollToSelected()
            }
        }
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        if self.collectionView.frame != self.bounds {
            self.collectionView.frame = self.bounds
            self.scrollToSelected()
        }
    }

    public func reload() {
        self.items = [.create] + self.store.own.map { .character(.own($0)) } + self.animoji.map { .character(.animoji($0)) }
        self.collectionView.reloadData()
    }

    private func scrollToSelected() {
        let selected = self.store.selected
        guard self.bounds.width > 0.0, let index = self.items.firstIndex(where: { item in
            if case let .character(character) = item {
                return character == selected
            }
            return false
        }) else {
            return
        }
        self.collectionView.layoutIfNeeded()
        self.collectionView.scrollToItem(at: IndexPath(item: index, section: 0), at: .centeredHorizontally, animated: false)
    }

    private func string(_ ru: String, _ uk: String, _ en: String) -> String {
        if self.languageCode.hasPrefix("ru") {
            return ru
        } else if self.languageCode.hasPrefix("uk") {
            return uk
        } else {
            return en
        }
    }

    private func thumbnail(_ character: BubblesMemojiCharacter) -> UIImage? {
        switch character {
        case let .own(id):
            return self.store.thumbnail(id)
        case let .animoji(name):
            if let image = self.thumbnails[name] {
                return image
            }
            if self.requestedThumbnails.insert(name).inserted {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    guard let image = BubblesAvatarKit.thumbnail(forAnimojiNamed: name) else {
                        return
                    }
                    DispatchQueue.main.async {
                        guard let self else {
                            return
                        }
                        self.thumbnails[name] = image
                        for cell in self.collectionView.visibleCells {
                            if let cell = cell as? BubblesMemojiPickerCell, cell.character == character {
                                cell.setImage(image)
                            }
                        }
                    }
                }
            }
            return nil
        }
    }

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.items.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        if let cell = cell as? BubblesMemojiPickerCell {
            switch self.items[indexPath.item] {
            case .create:
                cell.character = nil
                cell.setSymbol("plus")
                cell.setIsSelected(false)
                cell.accessibilityLabel = self.string("Создать мемоджи", "Створити мемоджі", "New Memoji")
            case let .character(character):
                cell.character = character
                if let image = self.thumbnail(character) {
                    cell.setImage(image)
                } else if case .own = character {
                    cell.setSymbol("face.smiling")
                } else {
                    cell.setImage(nil)
                }
                let isSelected = character == self.store.selected
                cell.setIsSelected(isSelected)
                switch character {
                case let .animoji(name):
                    cell.accessibilityLabel = name
                case .own:
                    cell.accessibilityLabel = self.string("Мой мемоджи", "Мій мемоджі", "My Memoji")
                }
                cell.accessibilityTraits = isSelected ? [.button, .selected] : .button
            }
        }
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        switch self.items[indexPath.item] {
        case .create:
            self.createRequested?()
        case let .character(character):
            self.select(character)
        }
    }

    private func select(_ character: BubblesMemojiCharacter) {
        self.store.selected = character
        for cell in self.collectionView.visibleCells {
            if let cell = cell as? BubblesMemojiPickerCell {
                cell.setIsSelected(cell.character == character)
            }
        }
        self.selected?(character)
    }

    public func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard case let .character(.own(id)) = self.items[indexPath.item] else {
            return nil
        }
        let title = self.string("Удалить", "Видалити", "Delete")
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: { [weak self] _ in
            return UIMenu(children: [UIAction(title: title, image: UIImage(systemName: "trash"), attributes: .destructive, handler: { _ in
                guard let self else {
                    return
                }
                let wasSelected = self.store.selected == .own(id)
                self.store.remove(id)
                self.reload()
                if wasSelected {
                    self.select(self.store.selected)
                }
            })])
        })
    }

    /// Apple's editor; what it makes is kept and selected before `completion(true)`. The caller presents it, and
    /// dismisses it on `completion`.
    public static func makeEditor(store: BubblesMemojiStore = .shared, completion: @escaping (Bool) -> Void) -> UIViewController? {
        return BubblesAvatarKit.editor(withDirectory: store.editorDirectory, completion: { data in
            guard let data, let character = store.add(data) else {
                completion(false)
                return
            }
            store.selected = character
            completion(true)
        })
    }
}

private final class BubblesMemojiPickerCell: UICollectionViewCell {
    var character: BubblesMemojiCharacter?

    private let background = UIView()
    private let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.background.backgroundColor = UIColor(white: 0.0, alpha: 0.35)
        self.background.layer.borderColor = UIColor.white.cgColor
        self.imageView.tintColor = .white
        self.imageView.clipsToBounds = true
        self.contentView.addSubview(self.background)
        self.contentView.addSubview(self.imageView)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.background.frame = self.contentView.bounds
        self.background.layer.cornerRadius = self.contentView.bounds.height / 2.0
        self.imageView.frame = self.contentView.bounds.insetBy(dx: 5.0, dy: 5.0)
        self.imageView.layer.cornerRadius = self.imageView.bounds.height / 2.0
    }

    func setImage(_ image: UIImage?) {
        self.imageView.contentMode = .scaleAspectFit
        self.imageView.image = image
    }

    func setSymbol(_ name: String) {
        self.imageView.contentMode = .center
        self.imageView.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22.0, weight: .medium))
    }

    func setIsSelected(_ isSelected: Bool) {
        self.background.layer.borderWidth = isSelected ? 2.0 : 0.0
    }
}
