import Foundation
import Vision

/// `sticky --read-pictures <file>…`, which only the app uses (F-55): one line for each file, "." and its text in Base64.
/// Not in the app itself: what macOS loads for this takes 50 MB, and the first time after an update more than a minute.
func readPictures(_ paths: ArraySlice<String>) {
    for path in paths {
        let text: String = autoreleasepool {
            let request = VNRecognizeTextRequest()
            // Vietnamese first: read as English, it loses its accents.
            let known = (try? request.supportedRecognitionLanguages()) ?? []
            request.recognitionLanguages = ["vi-VT", "en-US"].filter(known.contains)
            // A file that is gone or no picture has no text.
            try? VNImageRequestHandler(url: URL(fileURLWithPath: path)).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
        FileHandle.standardOutput.write(Data(("." + Data(text.utf8).base64EncodedString() + "\n").utf8))
    }
}
