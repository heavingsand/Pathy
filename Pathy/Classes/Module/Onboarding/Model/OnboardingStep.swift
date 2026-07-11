//
//  OnboardingStep.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit

/// 新手引导步骤，rawValue 即页序
enum OnboardingStep: Int, CaseIterable {
	case track
	case journey
	case vehicle
	case unit
	case review
	case dataSafe
	case location
	case ready

	var title: String {
		switch self {
		case .track: return "Track every drive"
		case .journey: return "Keep every journey"
		case .vehicle: return "What do you drive?"
		case .unit: return "Choose your unit"
		case .review: return "Help us improve"
		case .dataSafe: return "Your data is safe"
		case .location: return "Enable GPS location \naccess"
		case .ready: return "You're all set"
		}
	}

	var subtitle: String {
		switch self {
		case .track: return "Route, speed, and time — recorded \nautomatically."
		case .journey: return "Every drive is saved as a map you can \nrevisit and share."
		case .vehicle: return "Select your primary ride — you can change \nit anytime."
		case .unit: return "Pick how your speed and distance are \nshown."
		case .review: return "A quick rating on the App Store helps more drivers \ndiscover Pathy — it means a lot to us."
		case .dataSafe: return "Your routes and driving data are kept secure \nand private — they're yours alone."
		case .location: return "Pathy uses your location to map your route \nand measure speed while you record."
		case .ready: return "Your driving journal is ready — time to hit \nthe road."
		}
	}

	/// 顶部满宽底图（选择类步骤无底图）
	var image: UIImage? {
		switch self {
		case .track: return UIImage(resource: .onboardingStep1)
		case .journey: return UIImage(resource: .onboardingStep2)
		case .review: return UIImage(resource: .onboardingStep5)
		case .dataSafe: return UIImage(resource: .onboardingStep6)
		case .location: return UIImage(resource: .onboardingStep7)
		case .ready: return UIImage(resource: .onboardingStep8)
		case .vehicle, .unit: return nil
		}
	}

	/// 底部 Continue 按钮标题
	var buttonTitle: String {
		self == .location ? "Enable Location" : "Continue"
	}
}
