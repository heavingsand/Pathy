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

	public static func glass() -> Self {
		Self.init(normal: .glass())
	}

	public static func prominentGlass() -> Self {
		Self.init(normal: .prominentGlass())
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

			apply(normal, to: button)
			return
		}
		if button.state.contains(.selected) {
			var normal = normal
			if let t = selectedStyleTransformer {
				t(&normal)
			}
			apply(normal, to: button)
			return
		}
		if button.state.contains(.normal) {
			apply(normal, to: button)
		}
	}

	private func apply(_ style: ButtonStyle, to button: UIButton) {
		var config = style.buildConfiguration()
		if let customBackgroundView = style.customBackgroundView {
			config.background.customView = customBackgroundView
		} else if style.useCustomBackgroundView == true {
			config.background.customView = button.bud.backgroundView
		} else if #unavailable(iOS 26.0), style.base == .prominentGlass {
			let gradientView = button.prominentGlassGradientView
			// cornerStyle 为 .fixed 时降级背景跟随配置圆角，否则保持胶囊
			gradientView.fixedCornerRadius =
				style.cornerStyle == .fixed ? style.cornerRadius : nil
			config.background.customView = gradientView
		}
		if #unavailable(iOS 26.0), style.base == .prominentGlass {
			// 低版本无 Liquid Glass 自带按压/禁用反馈：按压降低整体透明度，禁用按惯例置 0.5。
			// 任何状态变化都会走到这里重算 alpha，外部手动设置的 alpha 会被覆盖
			let alpha: CGFloat
			if button.isHighlighted {
				alpha = 0.6
			} else if !button.isEnabled {
				alpha = 0.5
			} else {
				alpha = 1
			}
			if button.alpha != alpha {
				UIView.animate(withDuration: 0.15) {
					button.alpha = alpha
				}
			}
		}
		button.configuration = config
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
	/// 种子配置类型，决定 buildConfiguration 从哪个系统配置起步
	public enum BaseConfiguration: Sendable {
		case plain
		case glass
		case prominentGlass
	}

	public var base: BaseConfiguration = .plain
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
	/// 显式指定的背景视图，优先级高于 useCustomBackgroundView 和
	/// prominentGlass 低版本降级渐变；用于保留调用方自有背景（如渐变）不变
	public var customBackgroundView: UIView?
	private init() {}
	public static func plain() -> Self {
		Self.init()
	}

	/// iOS 26+ 为 Liquid Glass；以下降级为 plain + 系统材质毛玻璃（胶囊形）
	public static func glass() -> Self {
		var style = Self.init()
		style.base = .glass
		return style
	}

	/// iOS 26+ 为 prominent Liquid Glass；以下降级为水平渐变背景（白色前景，
	/// 默认胶囊，cornerStyle == .fixed 时跟随 cornerRadius，按压时透明度降低）
	public static func prominentGlass() -> Self {
		var style = Self.init()
		style.base = .prominentGlass
		return style
	}

	private func buildBaseConfiguration() -> UIButton.Configuration {
		switch base {
		case .plain:
			return .plain()
		case .glass:
			if #available(iOS 26.0, *) {
				return .glass()
			}
			
			return .plain()
		case .prominentGlass:
			if #available(iOS 26.0, *) {
				return .prominentGlass()
			}
			// 渐变背景视图在 applyStyle 中挂到 background.customView（需按钮实例做缓存）
			var cfg = UIButton.Configuration.plain()
			cfg.baseForegroundColor = .white
			return cfg
		}
	}

	func buildConfiguration(fullbackTo other: ButtonStyle? = nil)
		-> UIButton.Configuration
	{
		var cfg = buildBaseConfiguration()
		cfg.image = image ?? other?.image
		cfg.title = title ?? other?.title
		if let attributedTitle = (attributedTitle ?? other?.attributedTitle) {
			cfg.attributedTitle = AttributedString(attributedTitle)
		}
		if let style = cornerStyle ?? other?.cornerStyle {
			cfg.cornerStyle = style
		}

		if let textColor = textColor ?? other?.textColor {
			cfg.baseForegroundColor = textColor
		}
		if let insets = contentInsets ?? other?.contentInsets {
			cfg.contentInsets = insets
		} else if base == .plain {
			cfg.contentInsets = .init()
		}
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
		
		// 以下属性仅在显式设置时覆写，避免破坏 glass 种子配置自带的材质与形状
		if let cornerRadius = cornerRadius ?? other?.cornerRadius {
			cfg.background.cornerRadius = cornerRadius
		}
		if let stroke = stroke ?? other?.stroke {
			cfg.background.strokeColorTransformer = .init { $0 }
			cfg.background.strokeColor = stroke.color
			cfg.background.strokeWidth = stroke.width
			cfg.background.strokeOutset = stroke.outset ?? 0
		}
		if let visualEffect = visualEffect ?? other?.visualEffect {
			cfg.background.visualEffect = visualEffect
		}
		if #available(iOS 18.0, *) {
			(shadow ?? other?.shadow)?.applyStyle(to: &cfg)
		}
		if let backgroundColor = backgroundColor ?? other?.backgroundColor {
			cfg.background.backgroundColorTransformer = .init({ $0 })
			cfg.baseBackgroundColor = backgroundColor
			cfg.background.backgroundColor = backgroundColor
		}
		return cfg
	}
}
private enum AssociatedKeys {
	static var cfg: UInt8 = 0
	static var customBackgroundView: UInt8 = 0
	static var prominentGlassGradientView: UInt8 = 0
}
extension UIButton {
	
	public var cfg: ButtonConfiguration? {
		get {
			getAssociatedValue(for: &AssociatedKeys.cfg)
		}
		set {
			setAssociatedValue(newValue, for: &AssociatedKeys.cfg)
			// 直接赋值 cfg（未经 bud.create 创建）时，自动安装应用管道
			if newValue != nil, configurationUpdateHandler == nil {
				configurationUpdateHandler = { btn in
					btn.cfg?.applyStyle(to: btn)
				}
			}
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

	/// prominentGlass 在 iOS 26 以下的降级背景，按钮实例内缓存复用
	var prominentGlassGradientView: ProminentGlassGradientView {
		get {
			getAssociatedValue(
				for: &AssociatedKeys.prominentGlassGradientView,
				default: ProminentGlassGradientView.makeDefault()
			)
		}
	}
}

/// prominentGlass 在 iOS 26 以下的降级背景：水平渐变，默认胶囊圆角，可指定固定圆角
final class ProminentGlassGradientView: GradientView {
	/// 与 prominentGlass 降级观感一致的默认蓝紫水平渐变
	static func makeDefault() -> ProminentGlassGradientView {
		ProminentGlassGradientView(
			colors: [
				UIColor(red: 0.47, green: 0.56, blue: 1, alpha: 1),
				UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 1),
			],
			direction: .horizontal
		)
	}

	/// 显式固定圆角（对应 cornerStyle == .fixed），nil 时保持胶囊
	var fixedCornerRadius: CGFloat? {
		didSet {
			guard fixedCornerRadius != oldValue else { return }
			setNeedsLayout()
		}
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		if let fixedCornerRadius {
			layer.cornerRadius = fixedCornerRadius
			layer.cornerCurve = .continuous
		} else {
			layer.cornerRadius = min(bounds.width, bounds.height) / 2
			layer.cornerCurve = .circular
		}
	}
}

extension BUDWrapper where Base: UIButton {
	var backgroundView: BackgroundView {
		base.customBackgroundView
	}
}
