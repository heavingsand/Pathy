//
//  SearchPlaceViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import SnapKit
import UIKit

/// 搜索位置页（无导航栏）：搜索框 + debounce 搜索 + 结果列表，选中后回传并返回
final class SearchPlaceViewController: BUDViewController {

	// MARK: - Properties

	/// 选中地点回调（点 Cancel 或返回不回传）
	var onSelect: ((SearchPlace) -> Void)?

	private let debouncer = AsyncDebouncer(delay: 0.3)
	private var places: [SearchPlace] = []
	private var hasAutoFocused = false

	private lazy var searchBar = SearchPlaceBarView().then {
		$0.onTextChanged = { [weak self] text in self?.handleQueryChanged(text) }
	}

	private lazy var cancelButton = UIButton.bud.create(
		using: .plain().normal { style in
			style.title = "Cancel"
			style.font = .bud.medium(size: 15)
			style.textColor = UIColor(hexString: "#6665F1")
		}
	).then {
		$0.bud.addAction { [weak self] _ in self?.handleBack() }
	}

	private lazy var tableView = UITableView(frame: .zero, style: .plain).then {
		$0.backgroundColor = .clear
		$0.separatorStyle = .none
		$0.rowHeight = UITableView.automaticDimension
		$0.estimatedRowHeight = 60
		$0.contentInset = UIEdgeInsets(top: 2, left: 0, bottom: 18, right: 0)
		$0.keyboardDismissMode = .onDrag
		$0.register(SearchPlaceCell.self, forCellReuseIdentifier: SearchPlaceCell.reuseID)
		$0.dataSource = self
		$0.delegate = self
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		// 不设 title 且隐藏返回按钮，navBar 无可见内容自动整条隐藏
		navBar.setBackButtonHidden(true)
		commonInit()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		guard !hasAutoFocused else { return }
		hasAutoFocused = true
		searchBar.focus()
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutViews()
	}

	private func addSubviews() {
		view.addSubview(searchBar)
		view.addSubview(cancelButton)
		view.addSubview(tableView)
	}

	private func layoutViews() {
		searchBar.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide).offset(8)
			make.leading.equalTo(safeAreaLayoutGuide).offset(18)
		}
		cancelButton.snp.makeConstraints { make in
			make.leading.equalTo(searchBar.snp.trailing).offset(10)
			make.trailing.equalTo(safeAreaLayoutGuide).inset(18)
			make.centerY.equalTo(searchBar)
		}
		tableView.snp.makeConstraints { make in
			make.top.equalTo(searchBar.snp.bottom).offset(8)
			make.leading.trailing.equalToSuperview()
			make.bottom.equalToSuperview()
		}
	}

	// MARK: - Search

	private var currentQuery: String {
		searchBar.text.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	private func handleQueryChanged(_ text: String) {
		let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !query.isEmpty else {
			// 清空要同步做，不走 debounce；飞行中的旧响应由 currentQuery 守卫丢弃
			debouncer.cancel()
			places = []
			tableView.reloadData()
			return
		}
		debouncer.callOnMain { [weak self] in
			await self?.performSearch(query: query)
		}
	}

	private func performSearch(query: String) async {
		do {
			let result = try await MapboxService.fetchPlaces(query: query)
			// 乱序丢弃：响应回来时输入已变则忽略
			guard query == currentQuery else { return }
			places = result
			tableView.reloadData()
		} catch {
			guard query == currentQuery else { return }
			// 输入过程中的偶发失败静默保留旧结果，不打断连续输入
			BUDLog("Search place failed: \(error)")
		}
	}
}

// MARK: - UITableViewDataSource

extension SearchPlaceViewController: UITableViewDataSource {
	func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
		places.count
	}

	func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
		let cell = tableView.dequeueReusableCell(
			withIdentifier: SearchPlaceCell.reuseID,
			for: indexPath
		)
		if let cell = cell as? SearchPlaceCell, let place = places[safe: indexPath.row] {
			cell.configure(place: place, isLast: indexPath.row == places.count - 1)
		}
		return cell
	}
}

// MARK: - UITableViewDelegate

extension SearchPlaceViewController: UITableViewDelegate {
	func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
		tableView.deselectRow(at: indexPath, animated: true)
		guard let place = places[safe: indexPath.row] else { return }
		onSelect?(place)
		handleBack()
	}
}
