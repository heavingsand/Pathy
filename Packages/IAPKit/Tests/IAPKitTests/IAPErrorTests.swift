//
//  IAPErrorTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit

@Suite("错误类型")
struct IAPErrorTests {

    @Test("每个 case 都有面向开发者的错误描述")
    func allCasesHaveErrorDescription() {
        let errors: [IAPError] = [
            .productNotFound(productID: "com.test.premium"),
            .productsFetchFailed(underlying: TestError()),
            .purchaseFailed(underlying: TestError()),
            .verificationFailed(transactionID: 1, message: "bad signature"),
            .verificationFailed(transactionID: nil, message: "bad signature"),
            .serverConfirmationFailed(underlying: TestError()),
            .consumableDeliveryFailed(underlying: TestError()),
            .restoreFailed(underlying: TestError()),
            .subscriptionStatusFetchFailed(underlying: TestError()),
        ]

        for error in errors {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }

    @Test("productNotFound 描述包含商品 ID")
    func productNotFoundMentionsProductID() {
        let error = IAPError.productNotFound(productID: "com.test.premium")
        #expect(error.errorDescription?.contains("com.test.premium") == true)
    }
}
