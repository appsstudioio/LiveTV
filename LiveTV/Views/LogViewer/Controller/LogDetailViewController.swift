//
//  LogDetailViewController.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import UIKit
import SnapKit
import Then
import Combine

// 날짜 하나의 로그를 읽고, 복사·공유로 전달하는 화면
final class LogDetailViewController: BaseViewController {

    let subViews = LogDetailView()
    let viewModel: LogDetailViewModel

    // iOS 26: 기본 바 버튼을 써야 Liquid Glass 배경과 그룹 간격이 시스템 기준으로 적용된다.
    let shareButton = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), style: .plain, target: nil, action: nil).then {
        $0.accessibilityLabel = "공유"
    }

    let copyButton = UIBarButtonItem(image: UIImage(systemName: "doc.on.doc"), style: .plain, target: nil, action: nil).then {
        $0.accessibilityLabel = "복사"
    }

    init(day: AppLogStore.Day) {
        self.viewModel = LogDetailViewModel(day: day)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setBinding()
        viewModel.reload()
    }

    // MARK: - functions
    private func setBinding() {
        viewModel.state.updateUI.sink { [weak self] _ in
            guard let self = self else { return }
            self.subViews.textView.text = self.viewModel.text
            self.subViews.emptyLabel.isHidden = (self.viewModel.entryCount > 0)
            self.scrollToBottom()
        }.store(in: &cancellables)

        subViews.filterControl.addAction(UIAction { [weak self] _ in
            guard let self = self, LogFilter.allCases.indices.contains(self.subViews.filterControl.selectedSegmentIndex) else { return }
            self.viewModel.changeFilter(LogFilter.allCases[self.subViews.filterControl.selectedSegmentIndex])
        }, for: .valueChanged)

        copyButton.tapPublisher.sink { [weak self] in
            guard let self = self, self.viewModel.text.isEmpty == false else { return }
            UIPasteboard.general.string = self.viewModel.text
            ToastView.show(.success, message: "로그를 복사했습니다.")
        }.store(in: &cancellables)

        shareButton.tapPublisher.sink { [weak self] in
            self?.shareLog()
        }.store(in: &cancellables)
    }

    private func setupUI() {
        view.backgroundColor = .named(.backgroundColor)
        view.addSubview(subViews)
        setNavigationBarTitle(viewModel.day.date)
        navigationItem.rightBarButtonItems = [shareButton, copyButton]

        subViews.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }
        setContentScrollView(subViews.textView, for: .all)
    }

    // 가장 최근 로그가 보이도록 맨 아래로 간다.
    private func scrollToBottom() {
        let textView = subViews.textView
        guard textView.text.isEmpty == false else { return }
        DispatchQueue.main.async {
            textView.scrollRangeToVisible(NSRange(location: textView.text.utf16.count - 1, length: 1))
        }
    }

    // 보이는 로그 텍스트를 공유한다. 메신저나 메모에 보내서 전달할 수 있다.
    private func shareLog() {
        guard viewModel.text.isEmpty == false else {
            ToastView.show(.info, message: "공유할 로그가 없습니다.")
            return
        }
        let activityViewController = UIActivityViewController(activityItems: [viewModel.text], applicationActivities: nil)
        // 넓은 화면에서는 팝오버가 되므로 바 버튼을 기준으로 지정한다.
        activityViewController.popoverPresentationController?.sourceItem = shareButton
        present(activityViewController, animated: true)
    }
}
