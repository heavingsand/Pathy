import UIKit

public struct ButtonConfiguration {
	fileprivate private(set) var normal: ButtonStyle

	public typealias ButtonStyleTransformer = (_ style: inout ButtonStyle) -> Void

	fileprivate private(set) var disabledStyleTransformer: ButtonStyleTransformer?
	fileprivate private(set) var selectedStyleTransformer: ButtonStyleTransformer?

	public func normal(_ updateHandler: ButtonStyleTransformer) -> Self {
		var copy = self
		var style = copy.normal
		updateHandler(&style)
		copy.normal = style
		return copy
	}

	public mutating func updateNormal(use updateHandler: ButtonStyleTransformer) {
		var style = self.normal
		updateHandler(&style)
		self.normal = style
	}

	public func disabled(_ transformer: @escaping ButtonStyleTransformer) -> Self
	{
		var copy = self
		copy.disabledStyleTransformer = transformer
		return copy
	}

	public mutating func updateDisabled(
		use transformer: @escaping ButtonStyleTransformer
	) {
		var copy = self
		copy.disabledStyleTransformer = transformer
		self = copy
	}

	public func selected(_ transformer: @escaping ButtonStyleTransformer) -> Self
	{
		var copy = self
		copy.selectedStyleTransformer = transformer
		return copy
	}
	public mutating func updateSelected(
		use transformer: @escaping ButtonStyleTransformer
	) {
		var copy = self
		copy.selectedStyleTransformer = transformer
		self = copy
	}

	public static func plain() -> Self {
		Self.init()
	}

	private init(
		normal: ButtonStyle = .plain()
	) {
		self.normal = normal
	}

	fileprivate func applyStyle(to button: UIButton) {
		if button.state.contains(.disabled) {
			var normal = normal
			if button.state.contains(.selected) {
				if let t = disabledStyleTransformer {
					t(&normal)
				} else if let t = selectedStyleTransformer {
					t(&normal)
				}
			} else {
				if let t = disabledStyleTransformer {
					t(&normal)
				}
			}

			var config = normal.buildConfiguration()
			if normal.useCustomBackgroundView == true {
				config.background.customView = button.bud.backgroundView
			}
			button.configuration = config
			
			return
		}
		if button.state.contains(.selected) {
			var normal = normal
			if let t = selectedStyleTransformer {
				t(&normal)
			}
			var config = normal.buildConfiguration()
			if normal.useCustomBackgroundView == true {
				config.background.customView = button.bud.backgroundView
			}
			button.configuration = config
			
			return
		}
		if button.state.contains(.normal) {
			var config = normal.buildConfiguration()
			if normal.useCustomBackgroundView == true {
				config.background.customView = button.bud.backgroundView
			}
			button.configuration = config
			
		}
	}
}

public struct StrokeStyle: Sendable {
	public var width: CGFloat
	public var color: UIColor
	public var outset: CGFloat?
	public init(width: CGFloat, color: UIColor, outset: CGFloat? = nil) {
		self.width = width
		self.color = color
		self.outset = outset
	}
}
public struct ShadowStyle: @unchecked Sendable {
	public var color: UIColor = .clear
	public var opacity: CGFloat = 0
	public var radius: CGFloat = 0
	public var offset: CGSize = .zero
	public var path: UIBezierPath? = nil
	//    public init() {}
	init(
		color: UIColor = .clear,
		opacity: CGFloat = 0,
		radius: CGFloat = 0,
		offset: CGSize = .zero,
		path: UIBezierPath? = nil
	) {
		self.color = color
		self.opacity = opacity
		self.radius = radius
		self.offset = offset
		self.path = path
	}

}
@available(iOS 18.0, *)
extension ShadowStyle {
	func applyStyle(to cfg: inout UIButton.Configuration) {

		cfg.background.shadowProperties.color = color
		cfg.background.shadowProperties.opacity = opacity
		cfg.background.shadowProperties.radius = radius
		cfg.background.shadowProperties.offset = offset
		cfg.background.shadowProperties.path = path

	}
}
public struct ButtonStyle {
	public var font: UIFont?
	public var title: String?
	public var attributedTitle: NSAttributedString?
	public var textColor: UIColor?
	public var titleAlignment: UIButton.Configuration.TitleAlignment?
	public var image: UIImage?
	public var imagePlacement: NSDirectionalRectEdge?
	public var spacing: CGFloat?
	public var backgroundColor: UIColor?
	public var cornerRadius: CGFloat?
	public var stroke: StrokeStyle?
	public var visualEffect: UIVisualEffect?
	public var shadow: ShadowStyle?
	public var contentInsets: NSDirectionalEdgeInsets?
	public var cornerStyle: UIButton.Configuration.CornerStyle?
	public var useCustomBackgroundView: Bool?
	private init() {}
	public static func plain() -> Self {
		Self.init()
	}

	func buildConfiguration(fullbackTo other: ButtonStyle? = nil)
		-> UIButton.Configuration
	{
		var cfg = UIButton.Configuration.plain()
		cfg.image = image ?? other?.image
		cfg.title = title ?? other?.title
		if let attributedTitle = (attributedTitle ?? other?.attributedTitle) {
			cfg.attributedTitle = AttributedString(attributedTitle)
		}
		if let style = cornerStyle ?? other?.cornerStyle {
			cfg.cornerStyle = style
		}

		cfg.baseForegroundColor = textColor ?? other?.textColor
		cfg.contentInsets = contentInsets ?? other?.contentInsets ?? .init()
		cfg.imagePlacement =
			imagePlacement ?? other?.imagePlacement ?? cfg.imagePlacement
		cfg.imagePadding = spacing ?? other?.spacing ?? cfg.imagePadding
		cfg.titleAlignment =
			titleAlignment ?? other?.titleAlignment ?? cfg.titleAlignment
		cfg.titleTextAttributesTransformer = .init { container in
			var container = container
			container.font = font ?? other?.font ?? container.font
			container.foregroundColor =
				textColor ?? other?.textColor ?? container.foregroundColor
			return container
		}
		
		cfg.background.backgroundColorTransformer = .init({ $0 })
		cfg.background.cornerRadius = cornerRadius ?? other?.cornerRadius ?? 0
		cfg.background.strokeColorTransformer = .init { $0 }
		cfg.background.strokeColor = stroke?.color ?? other?.stroke?.color
		cfg.background.strokeWidth = stroke?.width ?? other?.stroke?.width ?? 0
		cfg.background.strokeOutset = stroke?.outset ?? other?.stroke?.outset ?? 0
		cfg.background.visualEffect = visualEffect ?? other?.visualEffect
		if #available(iOS 18.0, *) {
			(shadow ?? other?.shadow)?.applyStyle(to: &cfg)
		}
		cfg.baseBackgroundColor =
			backgroundColor ?? other?.backgroundColor ?? .clear
		cfg.background.backgroundColor =
			backgroundColor ?? other?.backgroundColor ?? .clear
		return cfg
	}
}
private enum AssociatedKeys {
	static var cfg: UInt8 = 0
	static var customBackgroundView: UInt8 = 0
}
extension UIButton {
	
	public var cfg: ButtonConfiguration? {
		get {
			getAssociatedValue(for: &AssociatedKeys.cfg)
		}
		set {
			setAssociatedValue(newValue, for: &AssociatedKeys.cfg)
			setNeedsUpdateConfiguration()
		}
	}
}

extension BUDWrapper where Base: UIButton {
	public static func create(using cfg: ButtonConfiguration) -> Base {
		let btn = Base()
		btn.configurationUpdateHandler = { btn in
			btn.cfg?.applyStyle(to: btn)
		}
		btn.cfg = cfg
		return btn

	}
	public func update(_ updater: (_ cfg: inout ButtonConfiguration) -> Void) {
		if var cfg = base.cfg {
			updater(&cfg)
			base.cfg = cfg
			base.setNeedsUpdateConfiguration()
		}
	}
}

// MARK: - Action

extension BUDWrapper where Base: UIButton {
	public func addAction(
		for event: UIControl.Event = .touchUpInside,
		action: @escaping (_ button: UIButton) -> Void
	) {
		base.addAction(
			UIAction(handler: { uiAction in
				if let sender = uiAction.sender as? UIButton {
					action(sender)
				}
			}),
			for: event
		)
	}
}


private extension UIButton {
	
	var customBackgroundView: BackgroundView {
		get {
			getAssociatedValue(
				for: &AssociatedKeys.customBackgroundView,
				default: BackgroundView()
			)
		}
	}
}

extension BUDWrapper where Base: UIButton {
	var backgroundView: BackgroundView {
		base.customBackgroundView
	}
}
