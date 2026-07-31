//
//  Analytics+Defaults.swift
//  Voca
//
//  Created by liujie on 2026/3/26.
//

import Foundation
import Defaults

#if DEBUG
nonisolated extension Defaults.Keys {
	nonisolated static let analysisServiceDebug = Key<Bool>(
		"analysisServiceDebug",
		default: false
	)
}
#endif
