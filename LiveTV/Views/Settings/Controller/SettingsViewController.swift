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

    // 다른 탭이나 로그 보기에서 돌아왔을 때 저장값과 상태를 다시 보여 준다.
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

    // 미리 받을 조각 수를 고른다. 넓은 화면에서는 팝오버가 되므로 누른 행을 기준으로 지정한다.
    private func showPrefetchPicker(from sourceView: UIView?) {
        let sheet = UIAlertController(title: "미리 받을 조각", message: "많을수록 끊김이 줄지만 데이터와 메모리를 더 씁니다.", preferredStyle: .actionSheet)
        CastRelaySettings.prefetchOptions.forEach { count in
            let title = viewModel.prefetchTitle(count) + (count == CastRelaySettings.prefetchCount ? " ✓" : "")
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.viewModel.savePrefetchCount(count)
            })
        }
        sheet.addAction(UIAlertAction(title: "취소", style: .cancel))
        sheet.popoverPresentationController?.sourceView = sourceView ?? view
        sheet.popoverPresentationController?.sourceRect = sourceView?.bounds ?? view.bounds
        present(sheet, animated: true)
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
        content.textProperties.color = row.isDestructive ? .named(.error) : .named(.contentPrimary)
        content.secondaryText = viewModel.value(for: row)
        content.secondaryTextProperties.font = ComponentFont.r13px.font
        content.secondaryTextProperties.color = .named(.contentTertiary)
        // 중계 서버 상태와 주소는 아이콘으로 한눈에 보여 준다(켜짐·Wi-Fi 연결은 초록, 꺼짐은 회색, 연결 없음은 빨강).
        if let icon = viewModel.icon(for: row) {
            content.image = UIImage(systemName: icon.name)
            content.imageProperties.tintColor = .named(icon.color)
        }
        cell.contentConfiguration = content
        cell.backgroundColor = .named(.backgroundBoxColor)

        // 재사용되는 셀이므로 오른쪽 부품은 매번 다시 정한다.
        cell.accessoryView = nil
        cell.accessoryType = (row == .vodBaseUrl || row == .relayPrefetch || row == .logView) ? .disclosureIndicator : .none
        cell.selectionStyle = row.isReadOnly ? .none : .default
        if row.isSwitch {
            let toggle = UISwitch()
            toggle.isOn = viewModel.isOn(row)
            toggle.addAction(UIAction { [weak self, weak toggle] _ in
                self?.viewModel.setOn(toggle?.isOn ?? false, for: row)
            }, for: .valueChanged)
            cell.accessoryView = toggle
        }
        return cell
    }
}

// MARK: - UITableViewDelegate
extension SettingsViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = viewModel.sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .vodBaseUrl:
            showVodBaseUrlEditor()
        case .vodReset:
            confirmVodReset()
        case .relayPrefetch:
            showPrefetchPicker(from: tableView.cellForRow(at: indexPath))
        case .logView:
            pushView(LogViewerViewController())
        case .relayStatus, .relayAddress, .relayKeepAlive, .logEnabled, .appVersion:
            break
        }
    }
}
