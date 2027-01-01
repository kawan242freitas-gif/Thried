import SwiftUI
import Photos
import PhotosUI
import AVFoundation
import UIKit

/// Retrieve only the paired movie of an explicitly selected, authorized
/// Live Photo. The app retains a private, compressed motion copy, not the
/// Photos library identifier or an external recording.
@MainActor enum PixelLivePhotoImporter{
    static func authorizedAsset(_ item:PhotosPickerItem)->PHAsset?{
        let status=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        guard status == .authorized || status == .limited,
              let identifier=item.itemIdentifier,
              let asset=PHAsset.fetchAssets(withLocalIdentifiers:[identifier],options:nil).firstObject,
              asset.mediaType == .image,asset.mediaSubtypes.contains(.photoLive) else{return nil}
        return asset
    }
    static func motion(for asset:PHAsset,highQuality:Bool) async throws -> PixelVideoMedia{
        let status=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        guard status == .authorized || status == .limited,
              asset.mediaType == .image,asset.mediaSubtypes.contains(.photoLive),
              PHAsset.fetchAssets(withLocalIdentifiers:[asset.localIdentifier],options:nil).firstObject != nil else{throw PixelVideoFiles.ImportError.unavailable}
        let resources=PHAssetResource.assetResources(for:asset)
        guard let resource=resources.first(where:{$0.type == .fullSizePairedVideo}) ??
                resources.first(where:{$0.type == .pairedVideo}) else{throw PixelVideoFiles.ImportError.unavailable}
        let target=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
        defer{try? FileManager.default.removeItem(at:target)}
        let options=PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed=true
        try await withCheckedThrowingContinuation{(continuation:CheckedContinuation<Void,Error>) in
            PHAssetResourceManager.default().writeData(for:resource,toFile:target,options:options){error in
                if let error{continuation.resume(throwing:error)}else{continuation.resume()}
            }
        }
        try Task.checkCancellation()
        let bytes=(try FileManager.default.attributesOfItem(atPath:target.path)[.size] as? NSNumber)?.intValue ?? 0
        guard bytes>0,bytes<=100_000_000 else{throw PixelVideoFiles.ImportError.tooLarge}
        let movie=try await PixelVideoFiles.importAsset(AVURLAsset(url:target),highQuality:highQuality)
        if Task.isCancelled{PixelVideoFiles.removeDraft(movie);throw CancellationError()}
        return movie
    }
}

/// AVPlayerLayer shows the actual motion content without video transport
/// chrome on top of the still photo. The enclosing viewer owns playback.
struct PixelLiveMotionLayer:UIViewRepresentable{
    let player:AVPlayer
    func makeUIView(context:Context)->Host{
        let view=Host()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player=player
        return view
    }
    func updateUIView(_ uiView:Host,context:Context){uiView.playerLayer.player=player}
    static func dismantleUIView(_ uiView:Host,coordinator:()){uiView.playerLayer.player=nil}
    final class Host:UIView{
        override class var layerClass:AnyClass{AVPlayerLayer.self}
        var playerLayer:AVPlayerLayer{layer as! AVPlayerLayer}
    }
}
