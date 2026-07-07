//
//  ProofCaptureView.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 09/06/2026.
//

import SwiftUI
import UIKit

struct ProofCaptureView: View {
    let onProofAccepted: () -> Void

    @State private var imageData: Data?
    @State private var validationResult: ProofValidationResult?
    @State private var isValidating = false
    @State private var isShowingCamera = false

    private let validator = ProofValidator()
    private var isCameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let imageData, let uiImage = UIImage(data: imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    VStack(spacing: 14) {
                        ContentUnavailableView(
                            "Submit Study Proof",
                            systemImage: "doc.text.viewfinder",
                            description: Text("Use a clear photo of real study work.")
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            Label("Notes or written answers", systemImage: "checkmark.circle")
                            Label("Worksheet or textbook work", systemImage: "checkmark.circle")
                            Label("Clear, readable text", systemImage: "checkmark.circle")
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Button {
                    isShowingCamera = true
                } label: {
                    Label(imageData == nil ? "Take Proof Photo" : "Retake Photo", systemImage: "camera")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isValidating || !isCameraAvailable)

                Button {
                    Task { await submitProof() }
                } label: {
                    HStack {
                        if isValidating {
                            ProgressView()
                        }
                        Text(isValidating ? "Checking Proof..." : "Submit Proof")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(imageData == nil || isValidating)

                if let validationResult {
                    VStack(spacing: 10) {
                        Text(validationResult.message)
                            .font(.footnote)
                            .foregroundStyle(validationResult.isValid ? .green : .red)
                            .multilineTextAlignment(.center)

                        if !validationResult.isValid {
                            Button("Try Another Photo") {
                                imageData = nil
                                self.validationResult = nil
                                isShowingCamera = true
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                Spacer()
            }
            .padding()
            .navigationTitle("Study Proof")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isShowingCamera) {
                ProofCameraPicker(imageData: $imageData) {
                    validationResult = nil
                }
                .ignoresSafeArea()
            }
            .interactiveDismissDisabled()
        }
    }

    private func submitProof() async {
        guard let imageData else { return }

        isValidating = true
        defer { isValidating = false }

        let result = await validator.validate(imageData: imageData)
        validationResult = result

        if result.isValid {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try? await Task.sleep(for: .milliseconds(700))
            onProofAccepted()
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}

private struct ProofCameraPicker: UIViewControllerRepresentable {
    @Binding var imageData: Data?
    let onImageCaptured: () -> Void

    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(imageData: $imageData, onImageCaptured: onImageCaptured, dismiss: dismiss)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        @Binding private var imageData: Data?
        private let onImageCaptured: () -> Void
        private let dismiss: DismissAction

        init(imageData: Binding<Data?>, onImageCaptured: @escaping () -> Void, dismiss: DismissAction) {
            _imageData = imageData
            self.onImageCaptured = onImageCaptured
            self.dismiss = dismiss
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                imageData = image.jpegData(compressionQuality: 0.9)
                onImageCaptured()
            }

            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}

#Preview {
    ProofCaptureView(onProofAccepted: {})
}
