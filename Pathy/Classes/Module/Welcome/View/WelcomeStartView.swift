//
//  WelcomeStartView.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import SwiftUI

struct WelcomeStartView: View {
    
    // MARK: - Properties
    
    /// 继续按钮点击回调
    var onContinue: () -> Void
    
    /// 隐私政策点击回调
    var onPrivacyPolicyTapped: () -> Void
    
    /// 用户协议点击回调
    var onTermsOfServiceTapped: () -> Void
    
    // MARK: - Body
    
    var body: some View {
        ZStack {
            // 背景图片
            Image("welcome_start_back")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
            
            VStack {
                Spacer()
                
                // 底部内容区域
                VStack(spacing: 0) {
                    // Welcome 文字
                    Text("Welcome to Pathy")
                        .font(.dmSansBold(size: 32))
                        .foregroundColor(.black)
                        .padding(.bottom, 50)
                    
                    // Continue 按钮
                    Button(action: {
                        onContinue()
                    }) {
                        Text("Continue")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        Color(hex: "778EFE"),
                                        Color(hex: "6665F1")
                                    ]),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .cornerRadius(23)
                    }
                    .padding(.horizontal, 15)
                    .padding(.bottom, 8)
                    
                    // 协议文字
                    agreementText
                        .padding(.horizontal, 50)
                        .padding(.bottom, kBottomSafeInset + 2)
                }
                .frame(maxWidth: .infinity)
                .background(Color.white)
            }
        }
    }
    
    // MARK: - Agreement Text
    
    private var agreementText: some View {
        let highlightColor = Color(hex: "6D76F6")
        
        return ClickableText(
            text: "By continuing, you agree to our Privacy Policy and Terms of Service.",
            highlightTexts: [
                ("Privacy Policy", highlightColor, onPrivacyPolicyTapped),
                ("Terms of Service", highlightColor, onTermsOfServiceTapped)
            ]
        )
    }
}

// MARK: - Clickable Text View (Pure SwiftUI)

struct ClickableText: View {
    let text: String
    let highlightTexts: [(text: String, color: Color, action: () -> Void)]
    
    var body: some View {
        Text(createAttributedString())
            .font(.avenirRoman(12))
            .multilineTextAlignment(.center)
            .lineLimit(nil)
            .environment(\.openURL, OpenURLAction { url in
                handleURLOpen(url)
            })
    }
    
    private func createAttributedString() -> AttributedString {
        var attributedString = AttributedString(text)
        attributedString.foregroundColor = .black
        
        for (index, highlight) in highlightTexts.enumerated() {
            if let range = attributedString.range(of: highlight.text) {
                attributedString[range].foregroundColor = highlight.color
                attributedString[range].link = URL(string: "action://\(index)")
            }
        }
        
        return attributedString
    }
    
    private func handleURLOpen(_ url: URL) -> OpenURLAction.Result {
        if url.scheme == "action", let indexString = url.host, let index = Int(indexString), index < highlightTexts.count {
            highlightTexts[index].action()
            return .handled
        }
        return .systemAction
    }
}


// MARK: - Preview

#Preview {
    WelcomeStartView(
        onContinue: {
            print("Continue tapped")
        },
        onPrivacyPolicyTapped: {
            print("Privacy Policy tapped")
        },
        onTermsOfServiceTapped: {
            print("Terms of Service tapped")
        }
    )
}

