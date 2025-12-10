//
//  BUDLogDefine.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/7.
//

import Foundation

// 打印函数
func BUDLog<T>(_ message:T, file:String = #file, funcName:String = #function, lineNum:Int = #line) {
    #if DEBUG
    let file = (file as NSString).lastPathComponent;
    print("[\(file):\(lineNum)] [\(Date())] \(message)");
    #endif
}
