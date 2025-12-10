//
//  Array+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/25.
//

import Foundation

public extension Array {
    
    /// 安全的获取数组的原生
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
    
    /// 数组元素去重，返回一个新数组
    func uniqued<Key: Hashable>(_ filter: (Element) -> Key) -> [Element] {
        var result = [Element]()
        var map = [Key: Element]()
        forEach { e in
            let key = filter(e)
            if map[key] == nil {
                map[key] = e
                result.append(e)
            }
        }
        return result
    }
    
    /// 修改数组元素
    /// - Parameters:
    ///   - keyPath: 键
    ///   - newValue: 新值
    ///   - condition: 条件
    mutating func updateAll<T>(_ keyPath: WritableKeyPath<Element, T>,
                               to newValue: T,
                               where condition: (Element) -> Bool = { _ in true }) {
        for index in indices where condition(self[index]) {
            self[index][keyPath: keyPath] = newValue
        }
    }
    
    /// 稳定排序算法，保证相等元素的相对顺序不变
    /// - Parameter areInIncreasingOrder: 比较函数，返回 true 表示第一个元素应该排在第二个元素前面
    /// - Returns: 排序后的新数组
    func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        // 使用归并排序实现稳定排序
        return mergeSort(self, by: areInIncreasingOrder)
    }
    
    /// 归并排序实现
    private func mergeSort<T>(_ array: [T], by areInIncreasingOrder: (T, T) -> Bool) -> [T] {
        guard array.count > 1 else { return array }
        
        let mid = array.count / 2
        let left = Array<T>(array[0..<mid])
        let right = Array<T>(array[mid..<array.count])
        
        return merge(
            mergeSort(left, by: areInIncreasingOrder),
            mergeSort(right, by: areInIncreasingOrder),
            by: areInIncreasingOrder
        )
    }
    
    /// 合并两个已排序的数组
    private func merge<T>(_ left: [T], _ right: [T], by areInIncreasingOrder: (T, T) -> Bool) -> [T] {
        var result: [T] = []
        var leftIndex = 0
        var rightIndex = 0
        
        while leftIndex < left.count && rightIndex < right.count {
            if areInIncreasingOrder(left[leftIndex], right[rightIndex]) {
                result.append(left[leftIndex])
                leftIndex += 1
            } else {
                result.append(right[rightIndex])
                rightIndex += 1
            }
        }
        
        // 添加剩余元素
        while leftIndex < left.count {
            result.append(left[leftIndex])
            leftIndex += 1
        }
        
        while rightIndex < right.count {
            result.append(right[rightIndex])
            rightIndex += 1
        }
        
        return result
    }
    
}

public extension Array where Element: Equatable {
    
    /// 替换元素
    mutating func replaceElement(_ elementToReplace: Element, with newElement: Element) {
        self = self.map { $0 == elementToReplace ? newElement : $0 }
    }
}
