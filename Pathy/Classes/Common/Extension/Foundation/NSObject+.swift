//
//  NSObject+.swift
//  Pathy
//
//  Created by liujie on 2026/7/1.
//

import Foundation

extension NSObjectProtocol {
		@inlinable
		@inline(__always)
		public func setAssociatedValue(
				_ value: @autoclosure () -> Any?,
				for key: UnsafeRawPointer,
				policy: objc_AssociationPolicy = .OBJC_ASSOCIATION_RETAIN_NONATOMIC
		) {
				objc_setAssociatedObject(self, key, value(), policy)
		}
		@inlinable
		@inline(__always)
		public func getAssociatedValue<T>(
				for key: UnsafeRawPointer,
				default: @autoclosure () -> T
		) -> T {
				if let value = objc_getAssociatedObject(self, key) as? T {
						return value
				}
				let defaultV = `default`()
				setAssociatedValue(defaultV, for: key)
				return defaultV
		}
		@inlinable
		@inline(__always)
		public func getAssociatedValue<T>(
				for key: UnsafeRawPointer
		) -> T? {
				objc_getAssociatedObject(self, key) as? T
		}
		@inlinable
		@inline(__always)
		public static func setAssociatedValue(
				_ value: @autoclosure () -> Any?,
				for key: UnsafeRawPointer,
				policy: objc_AssociationPolicy = .OBJC_ASSOCIATION_RETAIN_NONATOMIC
		) {
				objc_setAssociatedObject(self, key, value(), policy)
		}
		@inlinable
		@inline(__always)
		public static func getAssociatedValue<T>(
				for key: UnsafeRawPointer,
				default: @autoclosure () -> T
		) -> T {
				if let value = objc_getAssociatedObject(self, key) as? T {
						return value
				}
				let defaultV = `default`()
				setAssociatedValue(defaultV, for: key)
				return defaultV
		}
		@inlinable
		@inline(__always)
		public static func getAssociatedValue<T>(
				for key: UnsafeRawPointer
		) -> T? {
				objc_getAssociatedObject(self, key) as? T
		}
}
