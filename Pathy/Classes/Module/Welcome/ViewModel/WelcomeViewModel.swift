//
//  BUDWelcomeViewModel.swift
//  PicSlide
//
//  Created by Pan on 2025/8/29.
//

import Foundation

final class WelcomeViewModel {

    // MARK: - Property

    var datas: [WelcomeModel.Page] {
        return [
            .start,
        ]
    }

    // MARK: - Method

    func hasGuideBefore() -> Bool {
        return Setting.hasWelcomeBefore
    }

    func setHasGuideBefore() {
        Setting.hasWelcomeBefore = true
    }

    /// 匿名登录
    func login() async throws {
        _ = try await UserService.login()
    }

}
