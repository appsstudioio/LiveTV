//
//  SettingsViewController.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import UIKit
import SnapKit
import Then
import Combine

final class SettingsViewController: BaseViewController {

    let subViews = SettingsView()
    let viewModel = SettingsViewModel()

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setBinding()
    }

    // 다른 탭에서 돌아왔을 때 저장값을 다시 보여 준다.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        subViews.tableView.reloadData()
    }

    // MARK: - functions
    private func setBinding() {
        viewModel.state.updateUI.sink { [weak self] _ in
            self?.subViews.tableView.reloadData()
        }.store(in: &cancellables)
    }

    private func setupUI() {
        view.backgroundColor = .named(.backgroundColor)
        view.addSubview(subViews)
        hideNavigationLeftButton(hidden: true)
        setNavigationBarTitle("설정")

        subViews.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }
        setContentScrollView(subViews.tableView, for: .all)

        subViews.tableView.delegate = self
        subViews.tableView.dataSource = self
    }

    private func showVodBaseUrlEditor() {
        let alert = UIAlertController(title: "VOD URL",
                                      message: "VOD 채널을 열 때 이 주소로 이동합니다.\n예: https://tvwiki67.net/popular",
                                      preferredStyle: .alert)
        alert.addTextField { [weak self] textField in
            textField.placeholder = "https://tvwiki67.net/popular"
            textField.text = self?.viewModel.value(for: .vodBaseUrl)
            textField.keyboardType = .URL
            textField.autocapitalizationType = .none
            textField.autocorrectionType = .no
            textField.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel))
        alert.addAction(UIAlertAction(title: "저장", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let input = alert?.textFields?.first?.text ?? ""
            if self.viewModel.saveVodBaseUrl(input) {
                ToastView.show(.success, message: "VOD URL을 저장했습니다.")
            } else {
                ToastView.show(.error, message: "주소가 올바르지 않습니다.")
            }
        })
        present(alert, animated: true)
    }

    private func confirmVodReset() {
        alertConfirmWith(message: "VOD URL을 처음 값으로 되돌릴까요?\n\(VodSettings.defaultBaseUrl)") { [weak self] isOkay in
            guard isOkay else { return }
            self?.viewModel.resetVodBaseUrl()
        }
    }
}

// MARK: - UITableViewDataSource
extension SettingsViewController: UITableViewDataSource {

    func numberOfSections(in tableView: UITableView) -> Int {
        return viewModel.sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return viewModel.sections[section].rows.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return viewModel.sections[section].title
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return viewModel.sections[section].footer
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: UITableViewCell.identifier, for: indexPath)
        let row = viewModel.sections[indexPath.section].rows[indexPath.row]

        var content = UIListContentConfiguration.subtitleCell()
        content.text = row.title
        content.textProperties.font = ComponentFont.r15px.font
        content.textProperties.color = (row == .vodReset) ? .named(.error) : .named(.contentPrimary)
        content.secondaryText = viewModel.value(for: row)
        content.secondaryTextProperties.font = ComponentFont.r13px.font
        content.secondaryTextProperties.color = .named(.contentTertiary)
        cell.contentConfiguration = content
        cell.backgroundColor = .named(.backgroundBoxColor)
        cell.accessoryType = (row == .vodBaseUrl) ? .disclosureIndicator : .none
        cell.selectionStyle = (row == .appVersion) ? .none : .default
        return cell
    }
}

// MARK: - UITableViewDelegate
extension SettingsViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch viewModel.sections[indexPath.section].rows[indexPath.row] {
        case .vodBaseUrl:
            showVodBaseUrlEditor()
        case .vodReset:
            confirmVodReset()
        case .appVersion:
            break
        }
    }
}
