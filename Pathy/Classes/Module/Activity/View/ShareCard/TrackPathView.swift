//
//  TrackPathView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import CoreLocation
import UIKit

/// 原始轨迹折线视图（非地图）：经纬度归一化后按比例绘制紫色路径
final class TrackPathView: UIView {

	// MARK: - Properties

	/// 轨迹分段（分段间为暂停，不跨段连线）
	private var segments: [[CLLocationCoordinate2D]] = []

	/// 线宽相对短边的比例（导出高分辨率时保持视觉粗细一致）
	private let lineWidthRatio: CGFloat = 0.055

	/// 轨迹颜色（与地图轨迹 TrackingMapConfig.default.routeColor 一致）
	private let trackColor = UIColor(red: 0.45, green: 0.51, blue: 0.98, alpha: 1)

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		isOpaque = false
		backgroundColor = .clear
		contentMode = .redraw
	}

	// MARK: - Public

	func configure(segments: [[CLLocation]]) {
		self.segments = segments.map { $0.map(\.coordinate) }
		setNeedsDisplay()
	}

	// MARK: - Drawing

	override func draw(_ rect: CGRect) {
		let allPoints = segments.flatMap { $0 }
		guard !allPoints.isEmpty else { return }

		// 经纬度包围盒，经度按中纬度余弦修正，避免高纬度轨迹被横向拉伸
		let latitudes = allPoints.map(\.latitude)
		let longitudes = allPoints.map(\.longitude)
		guard
			let minLat = latitudes.min(), let maxLat = latitudes.max(),
			let minLon = longitudes.min(), let maxLon = longitudes.max()
		else { return }

		let midLat = (minLat + maxLat) / 2
		let lonScale = cos(midLat * .pi / 180)
		let mapWidth = (maxLon - minLon) * lonScale
		let mapHeight = maxLat - minLat

		let lineWidth = min(bounds.width, bounds.height) * lineWidthRatio
		let drawRect = bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
		guard drawRect.width > 0, drawRect.height > 0 else { return }

		// aspect-fit 居中：等比缩放到绘制区域内
		let scale: CGFloat
		if mapWidth <= 0 && mapHeight <= 0 {
			scale = 0
		} else {
			let scaleX = mapWidth > 0 ? drawRect.width / mapWidth : .greatestFiniteMagnitude
			let scaleY = mapHeight > 0 ? drawRect.height / mapHeight : .greatestFiniteMagnitude
			scale = min(scaleX, scaleY)
		}
		let offsetX = drawRect.midX - mapWidth * scale / 2
		let offsetY = drawRect.midY - mapHeight * scale / 2

		func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
			CGPoint(
				x: offsetX + (coordinate.longitude - minLon) * lonScale * scale,
				// 纬度向北增大，屏幕 y 向下增大，需翻转
				y: offsetY + (maxLat - coordinate.latitude) * scale
			)
		}

		let drawableSegments = segments.filter { $0.count >= 2 }
		if drawableSegments.isEmpty {
			// 无可连线的轨迹：画单点圆点
			let center = point(for: allPoints[0])
			let radius = lineWidth
			trackColor.setFill()
			UIBezierPath(
				ovalIn: CGRect(
					x: center.x - radius, y: center.y - radius,
					width: radius * 2, height: radius * 2
				)
			).fill()
			return
		}

		let path = UIBezierPath()
		path.lineWidth = lineWidth
		path.lineCapStyle = .round
		path.lineJoinStyle = .round
		for segment in drawableSegments {
			path.move(to: point(for: segment[0]))
			for coordinate in segment.dropFirst() {
				path.addLine(to: point(for: coordinate))
			}
		}
		trackColor.setStroke()
		path.stroke()
	}
}
