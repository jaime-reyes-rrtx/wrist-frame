import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let statusLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()

        Task {
            await importSharedImages()
        }
    }

    private func configureView() {
        view.backgroundColor = .systemBackground

        statusLabel.text = "Importing..."
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .headline)

        openButton.setTitle("Open WristFrame", for: .normal)
        openButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        openButton.addTarget(self, action: #selector(openContainingApp), for: .touchUpInside)
        openButton.isHidden = true

        doneButton.setTitle("Done", for: .normal)
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)

        let stackView = UIStackView(arrangedSubviews: [statusLabel, openButton, doneButton])
        stackView.axis = .vertical
        stackView.alignment = .center
        stackView.spacing = 16
        stackView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stackView.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func importSharedImages() async {
        let providers = extensionContext?.inputItems
            .compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] } ?? []

        var importedCount = 0
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            do {
                let data = try await loadImageData(from: provider)
                try saveToSharedInbox(data)
                importedCount += 1
            } catch {
                continue
            }
        }

        await MainActor.run {
            if importedCount == 0 {
                statusLabel.text = "No images found."
                openButton.isHidden = true
            } else if importedCount == 1 {
                statusLabel.text = "Image imported."
                openButton.isHidden = false
            } else {
                statusLabel.text = "\(importedCount) images imported."
                openButton.isHidden = false
            }
        }
    }

    private func loadImageData(from provider: NSItemProvider) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown))
                }
            }
        }
    }

    private func saveToSharedInbox(_ data: Data) throws {
        let fileManager = FileManager.default
        guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: WatchFrameConstants.appGroupIdentifier) else {
            throw CocoaError(.fileNoSuchFile)
        }

        let inboxURL = containerURL.appendingPathComponent(WatchFrameConstants.sharedInboxDirectoryName, isDirectory: true)
        try fileManager.createDirectory(at: inboxURL, withIntermediateDirectories: true)

        let destinationURL = inboxURL.appendingPathComponent("\(UUID().uuidString).image")
        try data.write(to: destinationURL, options: .atomic)
    }

    @objc private func openContainingApp() {
        guard let url = URL(string: "wristframe://import") else {
            finish()
            return
        }

        extensionContext?.open(url) { [weak self] _ in
            self?.finish()
        }
    }

    @objc private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
