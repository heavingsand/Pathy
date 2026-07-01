import UIKit

class BackgroundView: UIView {
	
	private lazy var imageView = {
		let imgView = UIImageView()
		imgView.contentMode = .scaleAspectFit
		return imgView
	}()
	private lazy var backgroundLayer = CAShapeLayer()

	var image: UIImage? {
		get { imageView.image }
		set { imageView.image = newValue }
	}

	var imagePlacement: ImagePlacement = .center(.zero)
	var shape: Shape = .capsule
	var imageSize: CGSize?
	var fillColor: UIColor? {
		get { backgroundLayer.fillColor.flatMap({ UIColor(cgColor: $0) }) }
		set {
			backgroundLayer.fillColor = newValue?.cgColor
		}
	}
	var backgroundInsets = UIEdgeInsets()
	var imageTransform: CGAffineTransform {
		get { imageView.transform }
		set { imageView.transform = newValue }
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}
	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		layer.addSublayer(backgroundLayer)
		backgroundLayer.cornerCurve = .continuous
		addSubview(imageView)
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		let backgroundFrame = bounds.inset(by: backgroundInsets)
		backgroundLayer.frame = backgroundFrame
		
		switch shape {
		case .capsule:
			backgroundLayer.path = UIBezierPath(
				roundedRect: backgroundLayer.bounds,
				cornerRadius: min(
					backgroundLayer.bounds.width,
					backgroundLayer.bounds.height
				) / 2
			).cgPath
		case .circle:
			let r = min(bounds.width, bounds.height)
			let frame = CGRect(
				x: (backgroundLayer.bounds.width - r) / 2,
				y:  (backgroundLayer.bounds.height - r) / 2,
				width: r,
				height: r
			)
			backgroundLayer.path = UIBezierPath(
				ovalIn: frame
			).cgPath
		case .roundedRect(let cornerRadius):
			backgroundLayer.path = UIBezierPath(
				roundedRect: backgroundLayer.bounds,
				cornerRadius:cornerRadius
			).cgPath
		case .rect:
			backgroundLayer.path = UIBezierPath(rect: backgroundLayer.bounds).cgPath
		}
		guard imageView.image != nil else { return }
		
		let size = {
			if let imageSize { return imageSize }
			imageView.sizeToFit()
			return imageView.frame.size
		}()
		let center: CGPoint
		switch imagePlacement {
		case .topLeading(let cGPoint):
			center = CGPoint(
				x: frame.minX + size.width / 2 + cGPoint.x,
				y: frame.minY + size.height / 2 + cGPoint.y
			)
		case .top(let cGPoint):
			center = CGPoint(
				x: frame.midX + cGPoint.x,
				y: frame.minY + size.height / 2 + cGPoint.y
			)
		case .topTrailing(let cGPoint):
			center = CGPoint(
				x: frame.maxX - size.width / 2 + cGPoint.x,
				y: frame.minY + size.height / 2 + cGPoint.y
			)
		case .leading(let cGPoint):
			center = CGPoint(
				x: frame.minX + size.width / 2 + cGPoint.x,
				y: frame.midY + cGPoint.y
			)
		case .center(let cGPoint):
			center = CGPoint(x: frame.midX + cGPoint.x, y: frame.midY + cGPoint.y)
		case .trailing(let cGPoint):
			center = CGPoint(
				x: frame.maxX - size.width / 2 + cGPoint.x,
				y: frame.midY + cGPoint.y
			)
		case .bottomLeading(let cGPoint):
			center = CGPoint(
				x: frame.minX + size.width / 2 + cGPoint.x,
				y: frame.maxY - size.height / 2 + cGPoint.y
			)
		case .bottom(let cGPoint):
			center = CGPoint(
				x: frame.midX + cGPoint.x,
				y: frame.maxY - size.height / 2 + cGPoint.y
			)
		case .bottomTrailing(let cGPoint):
			center = CGPoint(
				x: frame.maxX - size.width / 2 + cGPoint.x,
				y: frame.maxY - size.height / 2 + cGPoint.y
			)
		}
		imageView.center = center
		imageView.frame.size = size
	}
}

// MARK: - Types
extension BackgroundView {

	enum Shape {
		case capsule
		case circle
		case roundedRect(cornerRadius: CGFloat)
		case rect
	}
	enum ImagePlacement {
		case topLeading(CGPoint)
		case top(CGPoint)
		case topTrailing(CGPoint)
		case leading(CGPoint)
		case center(CGPoint)
		case trailing(CGPoint)
		case bottomLeading(CGPoint)
		case bottom(CGPoint)
		case bottomTrailing(CGPoint)
	}

}
