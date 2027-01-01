import CoreGraphics
import CoreML
import CoreText
import Foundation
import ImageIO
import Vision

// kind_eval: the app's own flat-vs-craft check without depth (ProcessingKit, compiled as it is), run on a folder of
// public photos on a Mac (GitHub runner). Prints numbers only; never ships in the app. Build and usage:
// tools/kind_eval/build.sh, HANDOFF.md 第 4 節.
//
//   kind-eval info                     what Vision can do on this machine, and the classifier's label names
//   kind-eval probe <image>...         each Vision request the check needs: works? how long?

/// ProcessingKit's only dependency on the app (the upright check's reading language; not used here).
enum AppLanguage { static let isJapanese = false }

@main
enum KindEval {
    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let args = Array(CommandLine.arguments.dropFirst())
        switch args.first ?? "" {
        case "info": info()
        case "probe": probe(Array(args.dropFirst()))
        default: print("usage: kind-eval info | probe <image>...")
        }
    }

    static func info() {
        print("#os \(ProcessInfo.processInfo.operatingSystemVersionString)")
        print("#compute \(MLComputeDevice.allComputeDevices.map { "\($0)" })")
        let classify = VNClassifyImageRequest()
        print("#classify revisions \(VNClassifyImageRequest.supportedRevisions.map { $0 }) current \(classify.revision) default \(VNClassifyImageRequest.defaultRevision)")
        for r in VNClassifyImageRequest.supportedRevisions {
            classify.revision = r
            let names = (try? classify.supportedIdentifiers()) ?? []
            print("#labels revision \(r): \(names.count)")
            print("L|\(r)|" + names.joined(separator: ","))
        }
        for (name, request) in requests() {
            let stages = (try? request.supportedComputeStageDevices) ?? [:]
            print("#stages \(name) rev \(request.revision): \(stages.map { "\($0.key.rawValue): \($0.value)" })")
        }
    }

    static func requests() -> [(String, VNImageBasedRequest)] {
        [("classify", VNClassifyImageRequest()), ("document", VNDetectDocumentSegmentationRequest()),
         ("rectangles", VisionPaths.sheetRectanglesRequest()), ("foreground", VNGenerateForegroundInstanceMaskRequest()),
         ("featurePrint", VNGenerateImageFeaturePrintRequest())]
    }

    static func probe(_ paths: [String]) {
        for path in paths {
            guard let data = FileManager.default.contents(atPath: path),
                  let cg = ImageMetadata.uprightThumbnail(of: data, maxPixelSize: 640) else {
                print("P|\(path)|unreadable")
                continue
            }
            let name = URL(fileURLWithPath: path).lastPathComponent
            for cpuOnly in [false, true] {
                for (kind, request) in requests() {
                    var note = ""
                    if cpuOnly {
                        do {
                            for (stage, devices) in try request.supportedComputeStageDevices {
                                if let cpu = devices.first(where: { if case .cpu = $0 { return true } else { return false } }) {
                                    request.setComputeDevice(cpu, for: stage)
                                } else {
                                    note += " no cpu for \(stage.rawValue)"
                                }
                            }
                        } catch { note += " stages: \(error.localizedDescription)" }
                    }
                    let start = Date()
                    let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
                    do {
                        try handler.perform([request])
                        let ms = Date().timeIntervalSince(start) * 1000
                        print("P|\(name)|\(cpuOnly ? "cpu" : "default")|\(kind)|ok|\(String(format: "%.0f", ms)) ms|\(summary(request, handler))\(note)")
                    } catch {
                        print("P|\(name)|\(cpuOnly ? "cpu" : "default")|\(kind)|FAILED|\(error)\(note)")
                    }
                }
            }
        }
    }

    static func summary(_ request: VNRequest, _ handler: VNImageRequestHandler) -> String {
        if let r = request as? VNClassifyImageRequest {
            let top = (r.results ?? []).sorted { $0.confidence > $1.confidence }.prefix(8)
            return "\(r.results?.count ?? 0) labels: " + top.map { "\($0.identifier) \(String(format: "%.2f", $0.confidence))" }.joined(separator: ", ")
        }
        if let r = request as? VNDetectDocumentSegmentationRequest {
            return (r.results ?? []).map { "conf \(String(format: "%.2f", $0.confidence)) box \($0.boundingBox)" }.joined(separator: "; ")
        }
        if let r = request as? VNDetectRectanglesRequest { return "\(r.results?.count ?? 0) rectangles" }
        if let r = request as? VNGenerateForegroundInstanceMaskRequest {
            guard let o = r.results?.first else { return "no foreground" }
            let mask = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: handler)
            return "\(o.allInstances.count) instances, mask \(mask == nil ? "FAILED" : "ok")"
        }
        if let r = request as? VNGenerateImageFeaturePrintRequest {
            return "feature print \(r.results?.first?.elementCount ?? 0)"
        }
        return ""
    }
}
