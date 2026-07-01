//
//  BUDTalkingVideoScriptInputView.swift
//  Selfie2pro
//
//  Created by Pan on 2025/10/30.
//

import UIKit

/// 文本输入组件（带占位、清空、计数）
final class RecordInputView: UIView, UITextViewDelegate {
    
    // MARK: - Public
    var textChanged: ((String) -> Void)?
    var maxCount: Int = 500 {
        didSet { updateCount() }
    }
    
    var text: String {
        get { textView.text }
        set { textView.text = newValue; textViewDidChange(textView) }
    }
    
    // MARK: - Init
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    // MARK: - UI
    private func setupUI() {
        backgroundColor = .white
        
        layer.cornerRadius = 6
        layer.borderWidth = 1
        layer.borderColor = UIColor(hexString: "#E0E0DE").cgColor
        
        addSubview(textView)
        addSubview(placeholderLabel)
        addSubview(clearButton)
        
        textView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 2, left: 10, bottom: 14, right: 44))
        }
        
        placeholderLabel.snp.makeConstraints { make in
            make.top.equalTo(textView.snp.top).offset(8)
            make.leading.equalTo(textView.snp.leading).offset(5)
            make.trailing.equalTo(textView.snp.trailing).offset(5)
        }
        
        clearButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-10)
            make.bottom.equalToSuperview().offset(-10)
            make.size.equalTo(10)
        }
    }
    
    // MARK: - Actions
    @objc private func clearButtonTapped() {
        textView.text = ""
        textViewDidChange(textView)
    }
    
    // MARK: - UITextViewDelegate
    func textViewDidChange(_ textView: UITextView) {
        // 限制长度
        if textView.text.count > maxCount {
            textView.text = String(textView.text.prefix(maxCount))
        }
        updateCount()
        textChanged?(textView.text)
    }
    
    private func updateCount() {
        let count = textView.text.count
        placeholderLabel.isHidden = count > 0
        clearButton.isHidden = count == 0
    }
    
    // MARK: - Lazy
    private lazy var textView: UITextView = {
        let textView = UITextView()
        textView.textColor = .black
        textView.backgroundColor = .clear
				textView.font = .bud.romanAvenir(size: 14)
        textView.delegate = self
        textView.isScrollEnabled = true
        return textView
    }()
    
    private lazy var placeholderLabel: UILabel = {
        let label = UILabel()
        label.text = "How was the drive? Add details about traffic, road conditions, or stops."
        label.textColor = UIColor(hexString: "#8F8F8F")
        label.font = .bud.romanAvenir(size: 14)
        label.numberOfLines = 0
        return label
    }()
    
    private lazy var clearButton: UIButton = {
        let button = UIButton()
        button.setImage(UIImage(resource: .recordInputClear), for: .normal)
        button.backgroundColor = UIColor.white
        button.layer.cornerRadius = 5
        button.addTarget(self, action: #selector(clearButtonTapped), for: .touchUpInside)
        button.isHidden = true
        button.setHitEdges(8, 8, 8, 8)
        return button
    }()
    
}


