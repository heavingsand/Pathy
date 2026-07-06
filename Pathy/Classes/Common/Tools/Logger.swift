import Foundation
import os
//import Puppy
//import UniformTypeIdentifiers

nonisolated public enum Logger {
  
  private static let logObject = OSLog(subsystem: "Voca", category: "App")
//  private static let puppy = {
//    let console = OSLogger(
//      Bundle.main.bundleIdentifier ?? "",
//      logLevel: .info,
//      logFormat: LogFormatter.init()
//    )
//    let fileURL = URL.documentsDirectory.appendingPathComponent(
//      "App.log",
//      conformingTo: .log
//    )
//    let file = try! FileLogger(
//      "\( Bundle.main.bundleIdentifier ?? "").file",
//      logLevel: .info,
//      logFormat: LogFormatter(),
//      fileURL: fileURL
//    )  // Default permission is "640".
//
//    return Puppy(loggers: [console, file])
//  }()
  
  private static func log( _ message: @autoclosure () -> String,
//                           type: LogLevel,
                           type: OSLogType,
                           file: String = #file,
                           function: String = #function,
                           line: Int = #line) {
//    puppy
//      .logMessage(
//        type,
//        message: message(),
//        tag: "",
//        function: function,
//        file: file,
//        line: UInt(line),
//        swiftLogInfo: [:]
//      )
    let module = file.split(separator: "/").last.flatMap({ String($0) }) ?? ""
      os_log("%{public}@:%{public}d %{public}@\n%{public}@",
             log: logObject,
             type: type,
             module,
             line,
             function,
             message())
  }


  
  // MARK: - 对外静态快捷方法（保持原有调用姿势）
  public static func debug(
    _ message: @autoclosure () -> String,
    file: String = #file,
    function: String = #function,
    line: Int = #line
  ) {
    #if DEBUG
    log(
      message(),
      type: .debug,
      file: file,
      function: function,
      line: line
    )
    #endif
  }

  public static func info(
    _ message: @autoclosure () -> String,
    file: String = #file,
    function: String = #function,
    line: Int = #line
  ) {
    log(
      message(),
      type: .info,
      file: file,
      function: function,
      line: line
    )
  }

  public static func fault(
    _ message: @autoclosure () -> String,
    file: String = #file,
    function: String = #function,
    line: Int = #line
  ) {
    log(
      message(),
      type: .fault,
//      type: .critical,
      file: file,
      function: function,
      line: line
    )
  }

  public static func error(
    _ message: @autoclosure () -> String,
    file: String = #file,
    function: String = #function,
    line: Int = #line
  ) {
    log(
      message(),
      type: .error,
      file: file,
      function: function,
      line: line
    )
  }
}
//
//// MARK: - 辅助：统一日志文件夹
//private nonisolated enum LogsDirectory {
//  static let url: URL = {
//    let path = FileManager.default.urls(
//      for: .cachesDirectory,
//      in: .userDomainMask
//    ).first!
//    .appendingPathComponent("Logs", isDirectory: true)
//    try? FileManager.default.createDirectory(
//      at: path,
//      withIntermediateDirectories: true
//    )
//    return path
//  }()
//}
//
//struct LogFormatter: LogFormattable {
//  private let dateFormat = DateFormatter()
//
//  init() {
//    dateFormat.dateFormat = "HH:mm:ss"
//  }
//
//  func formatMessage(
//    _ level: LogLevel,
//    message: String,
//    tag: String,
//    function: String,
//    file: String,
//    line: UInt,
//    swiftLogInfo: [String: String],
//    label: String,
//    date: Date,
//    threadID: UInt64
//  ) -> String {
//    let date = dateFormatter(date, withFormatter: dateFormat)
//    let fileName = fileName(file)
//    let moduleName = moduleName(file)
//    return
//      "\(date) [\(level)] \(moduleName)/\(fileName)#L.\(line) \(function)\n\(message)"
//  }
//}
