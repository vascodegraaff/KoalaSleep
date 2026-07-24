import AVFoundation
import SwiftUI
import UIKit

/// A display-only preview for the capture session owned by
/// `ObjectHuntCameraService`. It never captures or persists an image.
struct ObjectHuntCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> ObjectHuntCameraPreviewView {
        let view = ObjectHuntCameraPreviewView()
        view.previewLayer.session = session
        view.updateVideoOrientation()
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: ObjectHuntCameraPreviewView, context: Context) {
        if view.previewLayer.session !== session {
            view.previewLayer.session = session
        }
        view.updateVideoOrientation()
    }

    static func dismantleUIView(_ view: ObjectHuntCameraPreviewView, coordinator: Void) {
        view.previewLayer.session = nil
    }
}

final class ObjectHuntCameraPreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        guard let previewLayer = layer as? AVCaptureVideoPreviewLayer else {
            preconditionFailure("ObjectHuntCameraPreviewView must use AVCaptureVideoPreviewLayer.")
        }
        return previewLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        previewLayer.videoGravity = .resizeAspectFill
        backgroundColor = .black
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateVideoOrientation()
    }

    /// Uses the active camera's sensor and gravity-aware rotation instead of a
    /// hardcoded portrait angle. Front and rear cameras can require different
    /// corrections, particularly on newer iPhone hardware.
    func updateVideoOrientation() {
        guard
            let connection = previewLayer.connection,
            let deviceInput = previewLayer.session?.inputs
                .compactMap({ $0 as? AVCaptureDeviceInput })
                .first
        else {
            return
        }

        let device = deviceInput.device
        let coordinator = AVCaptureDevice.RotationCoordinator(
            device: device,
            previewLayer: previewLayer
        )
        let angle = coordinator.videoRotationAngleForHorizonLevelPreview

        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }

        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = device.position == .front
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
