//
//  ScalableButton.swift
//  Voca
//
//  Created by liujie on 2026/1/16.
//

import UIKit

open class ScalableButton: UIButton {
  
  open override var isHighlighted: Bool {
    didSet {
      let scale: CGFloat = isHighlighted ? 0.9 : 1.0
      let alpha: CGFloat = isHighlighted ? 0.9 : 1.0
      UIView.animate(
				withDuration: 0.25, delay: 0,
        options: [.beginFromCurrentState, .allowUserInteraction]
      ) {
        self.transform = CGAffineTransform(scaleX: scale, y: scale)
        self.alpha = alpha
      }
    }
  }
}
