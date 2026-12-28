import SwiftUI
import AVFoundation

struct Scanner: UIViewRepresentable {
    let onCode: (String) -> Void
    func makeUIView(context: Context) -> ScannerView { ScannerView() }
    func updateUIView(_ view: ScannerView, context: Context) { view.onCode = onCode }
}

final class ScannerView: UIView, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    private let session = AVCaptureSession()
    private let output = AVCaptureMetadataOutput()
    private let queue = DispatchQueue(label: "camera")
    private let preview = AVCaptureVideoPreviewLayer()
    private let frameLayer = CAShapeLayer()
    private let lineLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        layer.addSublayer(preview)
        frameLayer.strokeColor = UIColor.green.cgColor
        frameLayer.fillColor = nil
        frameLayer.lineWidth = 5
        lineLayer.strokeColor = UIColor.red.cgColor
        lineLayer.lineWidth = 1
        layer.addSublayer(frameLayer)
        layer.addSublayer(lineLayer)
        AVCaptureDevice.requestAccess(for: .video) { ok in
            if ok { self.queue.async { self.setup() } }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else { return }
        session.beginConfiguration()
        session.addInput(input)
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.ean8, .ean13, .upce, .code128, .code39, .code93,
                                      .itf14, .interleaved2of5, .codabar]
        session.commitConfiguration()
        session.startRunning()
        DispatchQueue.main.async { self.setNeedsLayout() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        preview.frame = bounds
        let w = bounds.width * 0.8
        let r = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - w * 0.7) / 2,
                       width: w, height: w * 0.7)
        let p = UIBezierPath()
        for (x, dx) in [(r.minX, CGFloat(25)), (r.maxX, CGFloat(-25))] {
            for (y, dy) in [(r.minY, CGFloat(25)), (r.maxY, CGFloat(-25))] {
                p.move(to: CGPoint(x: x + dx, y: y))
                p.addLine(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y + dy))
            }
        }
        frameLayer.path = p.cgPath
        let line = UIBezierPath()
        line.move(to: CGPoint(x: r.minX, y: r.midY))
        line.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        lineLayer.path = line.cgPath
        if session.isRunning {
            output.rectOfInterest = preview.metadataOutputRectConverted(fromLayerRect: r)
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let obj = objects.first as? AVMetadataMachineReadableCodeObject,
              var code = obj.stringValue else { return }
        // iPhone czyta UPC-A jako EAN-13 z zerem na początku
        if obj.type == .ean13 && code.hasPrefix("0") { code.removeFirst() }
        onCode?(code)
    }
}
