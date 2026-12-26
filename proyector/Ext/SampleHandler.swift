import ReplayKit
import CoreImage
import ImageIO

class SampleHandler: RPBroadcastSampleHandler {
    private let server = Server()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var lastTime = 0.0

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        do { try server.start() } catch { finishBroadcastWithError(error) }
    }

    override func broadcastFinished() { server.stop() }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        let now = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard now - lastTime >= 1.0 / 15 else { return }
        lastTime = now
        // La extensión tiene poca memoria: se libera todo en cada cuadro.
        autoreleasepool {
            guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            var image = CIImage(cvPixelBuffer: buffer)
            if let n = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber,
               let o = CGImagePropertyOrientation(rawValue: n.uint32Value) {
                image = image.oriented(o)
            }
            let scale = min(1, 1280 / max(image.extent.width, image.extent.height))
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
            if let space = CGColorSpace(name: CGColorSpace.sRGB),
               let jpeg = context.jpegRepresentation(of: image, colorSpace: space, options: [quality: 0.6]) {
                server.publish(jpeg)
            }
        }
    }
}
