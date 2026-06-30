//
//  SaveActivityViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/18.
//

import UIKit
import SnapKit
import CoreLocation

/// 活动数据模型（用于传递数据）
struct ActivityData {
    let duration: TimeInterval
    let distance: Double
    let averageSpeed: Double
    let trackSegments: [[CLLocationCoordinate2D]]
    let useMiles: Bool
    let tripName: String
}

/// 保存活动页面 - 输入标题和备注后保存活动记录
final class SaveActivityViewController: BaseViewController {
    
    // MARK: - Properties
    
    /// 活动数据
    private let activityData: ActivityData
    
    /// 图片导出闭包
    private let exportImage: (@escaping (UIImage?) -> Void) -> Void
    
    /// 保存成功回调
    var onSaveSuccess: (() -> Void)?
    
    // MARK: - Initialization
    
    init(activityData: ActivityData, exportImage: @escaping (@escaping (UIImage?) -> Void) -> Void) {
        self.activityData = activityData
        self.exportImage = exportImage
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Life Cycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupKeyboardHandling()
    }
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        
        saveButton.setGradientBackground(colors: [UIColor(hexString: "#778EFE"), UIColor(hexString: "#6665F1")],  cornerRadius: 25)
    }
    
    // MARK: - Setup UI
    
    private func setupUI() {
        setupNavBar()
        navBar.setTitle("Your Record")
        
        // 添加标题输入框
        view.addSubview(titleTextField)
        titleTextField.snp.makeConstraints { make in
            make.top.equalTo(navBar.snp.bottom).offset(16)
            make.leading.equalToSuperview().offset(20)
            make.trailing.equalToSuperview().offset(-20)
            make.height.equalTo(42)
        }
        
        // 添加备注输入框
        view.addSubview(notesTextView)
        notesTextView.snp.makeConstraints { make in
            make.top.equalTo(titleTextField.snp.bottom).offset(14)
            make.leading.equalToSuperview().offset(20)
            make.trailing.equalToSuperview().offset(-20)
            make.height.equalTo(72)
        }
        
        view.addSubview(bottomView)
        bottomView.snp.makeConstraints { make in
            make.leading.bottom.trailing.equalToSuperview()
        }
        
        // 添加保存按钮
        bottomView.addSubview(saveButton)
        saveButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.trailing.equalToSuperview().offset(-20)
						make.bottom
						.equalTo(view.safeAreaLayoutGuide).inset(12)
            make.top.equalTo(25)
            make.height.equalTo(50)
        }
    }
    
    // MARK: - Keyboard Handling
    
    private func setupKeyboardHandling() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)
    }
    
    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
    
    // MARK: - Actions
    
    @objc private func handleBackTapped() {
        navigationController?.popViewController(animated: true)
    }
    
    @objc private func handleSaveTapped() {
        // 获取输入内容
        let title = titleTextField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let notes = notesTextView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // 验证标题
        guard !title.isEmpty else {
            ToastView.show(with: "Please enter a title for your activity.")
            return
        }
        
        ToastView.showActivity()
        
        // 导出轨迹图片并保存
        exportImage { [weak self] image in
            guard let self = self else { return }
            
            // 保存图片
            var imageName = ""
            if let image = image {
                imageName = ActivityRecord.saveTrackImage(image) ?? ""
            }
            
            // 创建活动记录
            let record = ActivityRecord(
                title: title,
                notes: notes,
                duration: self.activityData.duration,
                distance: self.activityData.distance,
                averageSpeed: self.activityData.averageSpeed,
                trackImageName: imageName,
                trackSegments: self.activityData.trackSegments
            )
            
            // 保存到数据库
            do {
                try ActivityRecordService.shared.save(record)
                BUDLog("Activity saved successfully: \(record.id)")
                
                ToastView.hidden()
                
                // 直接返回
                self.finishAndReturn()
            } catch {
                BUDLog("Failed to save activity: \(error)")
                ToastView.show(with: "Unable to save your activity. Please try again.")
            }
        }
    }
    
    // MARK: - Private Methods
    
    /// 借宿并返回首页
    private func finishAndReturn() {
        onSaveSuccess?()
        
        // 返回首页
        if let navigationController = navigationController {
            // 找到HomeViewController并返回
            if let homeVC = navigationController.viewControllers.first(where: { $0 is HomeViewController }) {
                navigationController.popToViewController(homeVC, animated: true)
            } else {
                navigationController.popToRootViewController(animated: true)
            }
        }
    }
    
    // MARK: - Lazyload
    
    /// 标题输入框
    private lazy var titleTextField: UITextField = {
        let textField = UITextField()
        textField.text = activityData.tripName
        textField.font = .romanAvenir(size: 14)
        textField.textColor = .black
        textField.borderStyle = .none
        textField.backgroundColor = .white
        textField.layer.cornerRadius = 6
        textField.layer.borderWidth = 1
        textField.layer.borderColor = UIColor(hexString: "#E0E0DE").cgColor
        textField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 0))
        textField.leftViewMode = .always
        textField.returnKeyType = .next
        textField.delegate = self
        return textField
    }()
    
    /// 内容输入框
    private lazy var notesTextView = RecordInputView()
    
    private lazy var bottomView: UIView = {
        let view = UIView()
        view.layer.shadowColor = UIColor.black.withAlphaComponent(0.075).cgColor
        view.layer.shadowOpacity = 1
        view.layer.shadowRadius = 9.6
        view.layer.shadowOffset = CGSize(width: 0, height: -2)
        view.layer.cornerRadius = 20
        view.backgroundColor = .white
        return view
    }()
    
    /// 保存按钮
    private lazy var saveButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setTitle("Save Activity", for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .dmSansSemiBold(size: 14)
        button.backgroundColor = UIColor(hexString: "#6366F1")
        button.layer.cornerRadius = 25
        button.addTarget(self, action: #selector(handleSaveTapped), for: .touchUpInside)
        return button
    }()
    
}

// MARK: - UITextFieldDelegate

extension SaveActivityViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField == titleTextField {
            notesTextView.becomeFirstResponder()
        }
        return true
    }
}

