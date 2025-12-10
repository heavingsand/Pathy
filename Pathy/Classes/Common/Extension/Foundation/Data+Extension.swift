//
//  Data+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/5/21.
//

import Foundation
import CryptoKit

extension Data {
    
    /// MD5 加密
    func md5() -> String {
        let hash = Insecure.MD5.hash(data: self)
        return hash.map { String(format: "%02hhx", $0) }.joined()
    }
}
