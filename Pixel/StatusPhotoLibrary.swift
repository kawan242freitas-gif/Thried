import SwiftUI
import Photos
import UIKit
import AVFoundation
import AVKit

// In-app photo gallery opened directly by the Status picker. Only authorized
// photo and video assets are listed; original images are requested only after a selection.
struct StatusPhotoAlbum: Identifiable {
    let collection: PHAssetCollection
    let cover: PHAsset
    let count: Int
    var id: String { collection.localIdentifier }
}

@MainActor final class StatusPhotoLibrary: ObservableObject {
    @Published private(set) var status:PHAuthorizationStatus
    @Published private(set) var assets: PHFetchResult<PHAsset>?
    @Published private(set) var albums: [StatusPhotoAlbum] = []
    @Published private(set) var selectedAlbum: PHAssetCollection?
    @Published private(set) var loading = false
    @Published var failed = false
    lazy var manager = PHCachingImageManager()
    private var request: PHImageRequestID?
    private var selectionToken: UUID?
    private var requesting = false

    init(passive:Bool=false){status=passive ? .notDetermined : PHPhotoLibrary.authorizationStatus(for:.readWrite)}

    var allowed: Bool { status == .authorized || status == .limited }
    var limited: Bool { status == .limited }
    private var options: PHFetchOptions {
        let options=PHFetchOptions()
        options.sortDescriptors=[NSSortDescriptor(key:"creationDate",ascending:false)]
        options.predicate=NSPredicate(format:"mediaType == %d OR mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        return options
    }
    func open() {
        guard !requesting else{return}
        if status == .notDetermined {
            requesting=true
            PHPhotoLibrary.requestAuthorization(for:.readWrite){_ in
                DispatchQueue.main.async{self.requesting=false;self.refresh()}
            }
        }else{refresh()}
    }
    func refresh() {
        status=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        guard allowed else{assets=nil;albums=[];selectedAlbum=nil;cancel();return}
        if let selectedAlbum {
            let selected=PHAssetCollection.fetchAssetCollections(withLocalIdentifiers:[selectedAlbum.localIdentifier],options:nil)
            self.selectedAlbum=selected.firstObject
        }
        reloadAssets()
        var available:[StatusPhotoAlbum]=[]
        var seen=Set<String>()
        for type in [PHAssetCollectionType.smartAlbum,.album] {
            let collections=PHAssetCollection.fetchAssetCollections(with:type,subtype:.any,options:nil)
            collections.enumerateObjects{collection,_,_ in
                guard collection.assetCollectionSubtype != .smartAlbumAllHidden,
                      seen.insert(collection.localIdentifier).inserted else{return}
                let photos=PHAsset.fetchAssets(in:collection,options:self.options)
                if let cover=photos.firstObject {
                    available.append(StatusPhotoAlbum(collection:collection,cover:cover,count:photos.count))
                }
            }
        }
        albums=available
    }
    /// On returning from a cancelled document menu, the recent grid needs
    /// only one asset fetch. Rebuilding every smart/user album is unnecessary
    /// unless photo authorization has actually changed.
    func refreshRecentForAttachmentReturn(){
        selectedAlbum=nil
        let current=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        if current != status || current == .limited{
            // Limited selections can change without changing the status.
            refresh()
        }else if allowed{
            reloadAssets()
        }else{
            assets=nil;albums=[];cancel()
        }
    }
    func selectAlbum(_ collection:PHAssetCollection?) {
        selectedAlbum=collection
        reloadAssets()
    }
    private func reloadAssets() {
        guard allowed else{return}
        manager.stopCachingImagesForAllAssets()
        if let selectedAlbum{assets=PHAsset.fetchAssets(in:selectedAlbum,options:options)}
        else{assets=PHAsset.fetchAssets(with:options)}
    }
    func pick(_ asset:PHAsset,highQuality:Bool=false,onPhoto:@escaping(Data)->Void) {
        guard allowed,!loading,asset.mediaType == .image else{return}
        loading=true
        let token=UUID()
        selectionToken=token
        let options=PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        // An explicitly chosen iCloud photo may be retrieved; scrolling never
        // downloads original media or uploads anything from the device.
        options.isNetworkAccessAllowed=true
        let dimension:CGFloat=highQuality ? 2400:1600
        request=manager.requestImage(for:asset,targetSize:CGSize(width:dimension,height:dimension),contentMode:.aspectFit,options:options){image,info in
            if info?[PHImageResultIsDegradedKey] as? Bool == true{return}
            DispatchQueue.main.async {
                guard self.selectionToken == token else{return}
                self.request=nil;self.selectionToken=nil;self.loading=false
                guard info?[PHImageCancelledKey] as? Bool != true,self.allowed else{return}
                guard let image,let data=PixelPhotoJPEG.normalize(image,maxDimension:dimension) else{self.failed=true;return}
                let bounded:Data?=highQuality ? PixelPhotoJPEG.fitAttachment(data):data
                guard let bounded else{self.failed=true;return}
                onPhoto(bounded)
            }
        }
    }
    func pickVideo(_ asset:PHAsset,onVideo:@escaping(AVAsset)->Void) {
        guard allowed,!loading,asset.mediaType == .video else{return}
        loading=true
        let token=UUID()
        selectionToken=token
        let options=PHVideoRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed=true
        request=manager.requestAVAsset(forVideo:asset,options:options){video,_,info in
            DispatchQueue.main.async {
                guard self.selectionToken==token else{return}
                self.request=nil;self.selectionToken=nil;self.loading=false
                guard info?[PHImageCancelledKey] as? Bool != true,self.allowed else{return}
                guard let video else{self.failed=true;return}
                onVideo(video)
            }
        }
    }
    func stop() { cancel();manager.stopCachingImagesForAllAssets() }
    func cancel() {
        if let request{manager.cancelImageRequest(request)}
        request=nil;selectionToken=nil;loading=false
    }
    func openSettings() {
        if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}
    }
}

struct StatusPhotoThumbnail: View {
    let asset: PHAsset
    let manager: PHCachingImageManager
    let side: CGFloat
    var cameraStyle=false
    var showVideoBadge=true
    @State private var image: UIImage?
    @State private var request: PHImageRequestID?
    @State private var requestedID: String?
    @State private var displayedID: String?

    var body: some View {
        ZStack {
            Rectangle().fill(accountSheetCard)
            if displayedID==asset.localIdentifier,let image{Image(uiImage:image).resizable().scaledToFill().frame(width:side,height:side).clipped().allowsHitTesting(false)}
            else{Image(systemName:"photo").font(.system(size:24)).foregroundStyle(pixelMuted)}
            if asset.mediaType == .video && showVideoBadge {
                let seconds = asset.duration.isFinite ? max(0,Int(asset.duration.rounded())) : 0
                HStack(spacing:3) {
                    if !cameraStyle{Image(systemName:"video.fill").font(.system(size:10))}
                    Text(String(format:"%d:%02d",seconds/60,seconds%60)).font(.system(size:cameraStyle ? 13:11,weight:cameraStyle ? .medium:.semibold))
                }.foregroundStyle(.white).padding(.horizontal,4).padding(.vertical,3)
                    .background(cameraStyle ? Color.clear:Color.black.opacity(0.62),in:RoundedRectangle(cornerRadius:5))
                    .shadow(color:cameraStyle ? .black.opacity(0.7):.clear,radius:2)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:cameraStyle ? .bottomLeading:.bottomTrailing).padding(cameraStyle ? 1:4)
            }else if asset.mediaSubtypes.contains(.photoLive) {
                DemoLivePhotoBadge().frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomLeading).padding(5)
            }
        }.frame(width:side,height:side).clipped().accessibilityHidden(true)
        .onAppear{load()}
        .onChange(of:asset.localIdentifier){_,_ in stop();image=nil;displayedID=nil;load()}
        .onDisappear{stop()}
    }
    private func load() {
        let id=asset.localIdentifier
        requestedID=id
        let dimension=max(1,min(512,ceil(side*UIScreen.main.scale)))
        let options=PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed=false
        request=manager.requestImage(for:asset,targetSize:CGSize(width:dimension,height:dimension),contentMode:.aspectFill,options:options){photo,_ in
            DispatchQueue.main.async{if requestedID==id,let photo{image=photo;displayedID=id}}
        }
    }
    private func stop() {
        if let request{manager.cancelImageRequest(request)}
        request=nil;requestedID=nil
    }
}

struct StatusSelectedVideo: Identifiable {
    let id=UUID()
    let asset: AVAsset
}
struct StatusVideoPreview: View {
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer
    init(video:StatusSelectedVideo){_player=State(initialValue:AVPlayer(playerItem:AVPlayerItem(asset:video.asset)))}
    var body:some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing:16) {
                AccountHeader(title:"Prévia do vídeo",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}
                    .padding(.top,10)
                VideoPlayer(player:player).frame(maxWidth:.infinity,maxHeight:.infinity)
                Text("Prévia local do vídeo")
                    .font(.footnote).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(12)
            }
        }.preferredColorScheme(.dark).onDisappear{player.pause()}
    }
}

// Compose a local contact sheet from explicitly selected real photos only.
// A single normalized JPEG is returned; source files are neither modified nor
// copied into the Pixel database.
enum StatusPhotoLayout {
    static func compose(_ data:[Data])->Data? {
        let images=data.compactMap{UIImage(data:$0)}
        guard images.count==data.count,(2...6).contains(images.count) else{return nil}
        let rows=(images.count+1)/2
        let width:CGFloat=1080
        let gap:CGFloat=4
        let unit=(width-gap)/2
        let size=CGSize(width:width,height:CGFloat(rows)*unit+CGFloat(rows-1)*gap)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let rendered=UIGraphicsImageRenderer(size:size,format:format).image{context in
            context.cgContext.setFillColor(UIColor.black.cgColor);context.cgContext.fill(CGRect(origin:.zero,size:size))
            for (index,image) in images.enumerated() {
                let row=index/2,column=index%2
                let spans=images.count.isMultiple(of:2)==false && index==images.count-1
                let tile=CGRect(x:CGFloat(column)*(unit+gap),y:CGFloat(row)*(unit+gap),width:spans ? width:unit,height:unit)
                let scale=max(tile.width/max(1,image.size.width),tile.height/max(1,image.size.height))
                let w=image.size.width*scale,h=image.size.height*scale
                context.cgContext.saveGState();context.cgContext.clip(to:tile)
                image.draw(in:CGRect(x:tile.midX-w/2,y:tile.midY-h/2,width:w,height:h))
                context.cgContext.restoreGState()
            }
        }
        return PixelPhotoJPEG.normalize(rendered)
    }
}
