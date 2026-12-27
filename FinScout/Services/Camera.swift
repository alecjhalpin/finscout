@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// The capture session, used only from its own queue.
final class CameraEngine: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "finscout.camera")
    private let output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var isConfigured = false
    private var pending: CheckedContinuation<Data?, Never>?

    struct Capabilities: Sendable { var hasTorch: Bool; var zooms: [Double] }

    /// nil when there is no usable camera.
    func start() async -> Capabilities? {
        await withCheckedContinuation { c in
            queue.async { [self] in
                if !isConfigured {
                    let found = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera], mediaType: .video, position: .back).devices.first
                    guard let d = found, let input = try? AVCaptureDeviceInput(device: d) else { c.resume(returning: nil); return }
                    session.beginConfiguration()
                    session.sessionPreset = .photo
                    guard session.canAddInput(input), session.canAddOutput(output) else { session.commitConfiguration(); c.resume(returning: nil); return }
                    session.addInput(input)
                    session.addOutput(output)
                    session.commitConfiguration()
                    device = d
                    isConfigured = true
                }
                if !session.isRunning { session.startRunning() }
                guard let d = device else { c.resume(returning: nil); return }
                let unit = d.displayVideoZoomFactorMultiplier
                let zooms = [0.5, 1, 2].filter { let f = $0 / unit; return f >= d.minAvailableVideoZoomFactor && f <= d.maxAvailableVideoZoomFactor }
                c.resume(returning: Capabilities(hasTorch: d.hasTorch, zooms: zooms))
            }
        }
    }
    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }

    private func configure(_ body: @escaping @Sendable (AVCaptureDevice) -> Void) {
        queue.async { [self] in
            guard let d = device, (try? d.lockForConfiguration()) != nil else { return }
            body(d)
            d.unlockForConfiguration()
        }
    }
    func setTorch(_ on: Bool) { configure { d in if d.hasTorch && d.isTorchModeSupported(on ? .on : .off) { d.torchMode = on ? .on : .off } } }
    func setZoom(_ z: Double) { configure { d in d.videoZoomFactor = min(max(z / d.displayVideoZoomFactorMultiplier, d.minAvailableVideoZoomFactor), d.maxAvailableVideoZoomFactor) } }
    func focus(at p: CGPoint) {
        configure { d in
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = p; d.focusMode = d.isFocusModeSupported(.continuousAutoFocus) ? .continuousAutoFocus : .autoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = p; d.exposureMode = d.isExposureModeSupported(.continuousAutoExposure) ? .continuousAutoExposure : .autoExpose }
        }
    }

    func capture() async -> Data? {
        await withCheckedContinuation { c in
            queue.async { [self] in
                guard session.isRunning, pending == nil else { c.resume(returning: nil); return }
                pending = c
                output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { [self] in
            pending?.resume(returning: data)
            pending = nil
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let engine: CameraEngine
    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onTap: ((CGPoint) -> Void)?
        @objc func tapped(_ g: UITapGestureRecognizer) { onTap?(preview.captureDevicePointConverted(fromLayerPoint: g.location(in: self))) }
    }
    func makeUIView(context: Context) -> Preview {
        let v = Preview()
        v.preview.session = engine.session
        v.preview.videoGravity = .resizeAspectFill
        v.onTap = { [engine] in engine.focus(at: $0) }
        v.addGestureRecognizer(UITapGestureRecognizer(target: v, action: #selector(Preview.tapped)))
        v.isAccessibilityElement = true
        v.accessibilityLabel = "Camera preview. Tap to focus."
        return v
    }
    func updateUIView(_ v: Preview, context: Context) {}
}
