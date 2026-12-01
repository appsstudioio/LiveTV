//
//  LogViewerViewController.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import UIKit
import SnapKit
import Then
import Combine

// 날짜별 로그 목록. 날짜를 누르면 상세 화면(LogDetailViewController)이 열리고, 날짜는 밀어서 삭제한다.
final class LogViewerViewController: BaseViewController {

    let subViews = LogViewerView()
    let viewModel = LogViewerViewModel()

    // iOS 26: 기본 바 버튼을 써야 Liquid Glass 배경과 그룹 간격이 시스템 기준으로 적용된다.
    let deleteAllButton = UIBarButtonItem(image: UIImage(systemName: "trash"), style: .plain, target: nil, action: nil).then {
        $0.accessibilityLabel = "전체 삭제"
    }

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setBinding()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        viewModel.reload()
    }

    // MARK: - functions
    private func setBinding() {
        viewModel.state.updateUI.sink { [weak self] _ in
            guard let self = self else { return }
            self.subViews.emptyLabel.isHidden = (self.viewModel.items.isEmpty == false)
            self.deleteAllButton.isEnabled = (self.viewModel.items.isEmpty == false)
            self.subViews.tableView.reloadData()
        }.store(in: &cancellables)

        deleteAllButton.tapPublisher.sink { [weak self] in
            self?.confirmDeleteAll()
        }.store(in: &cancellables)
    }

    private func setupUI() {
        view.backgroundColor = .named(.backgroundColor)
        view.addSubview(subViews)
        setNavigationBarTitle("로그")
        navigationItem.rightBarButtonItem = deleteAllButton
        deleteAllButton.isEnabled = false

        subViews.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }
        setContentScrollView(subViews.tableView, for: .all)

        subViews.tableView.delegate = self
        subViews.tableView.dataSource = self
    }

    private func confirmDeleteAll() {
        alertConfirmWith(message: "쌓인 로그를 모두 삭제할까요?") { [weak self] isOkay in
            guard isOkay else { return }
            self?.viewModel.deleteAll()
            ToastView.show(.success, message: "로그를 삭제했습니다.")
        }
    }

    private func confirmDelete(at index: Int) {
        guard viewModel.items.indices.contains(index) else { return }
        alertConfirmWith(message: "\(viewModel.items[index].date) 로그를 삭제할까요?") { [weak self] isOkay in
            guard isOkay else { return }
            self?.viewModel.delete(at: index)
        }
    }
}

// MARK: - UITableViewDataSource
extension LogViewerViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return viewModel.items.count
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return viewModel.items.isEmpty ? nil : "날짜를 누르면 그날의 로그를 볼 수 있고, 밀어서 삭제합니다."
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: UITableViewCell.identifier, for: indexPath)
        guard viewModel.items.count > indexPath.row else { return cell }
        let item = viewModel.items[indexPath.row]

        var content = UIListContentConfiguration.subtitleCell()
        content.text = item.date
        content.textProperties.font = ComponentFont.r15px.font
        content.textProperties.color = .named(.contentPrimary)
        content.secondaryText = item.summary
        content.secondaryTextProperties.font = ComponentFont.r13px.font
        content.secondaryTextProperties.color = .named(.contentTertiary)
        cell.contentConfiguration = content
        cell.backgroundColor = .named(.backgroundBoxColor)
        cell.accessoryType = .disclosureIndicator
        return cell
    }
}

// MARK: - UITableViewDelegate
extension LogViewerViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard viewModel.items.count > indexPath.row else { return }
        pushView(LogDetailViewController(day: viewModel.items[indexPath.row].day))
    }

    // 밀어서 날짜 하나의 로그를 삭제한다. 확인 창을 거친 뒤 지운다.
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let action = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, completion in
            self?.confirmDelete(at: indexPath.row)
            completion(false)
        }
        return UISwipeActionsConfiguration(actions: [action])
    }
}
