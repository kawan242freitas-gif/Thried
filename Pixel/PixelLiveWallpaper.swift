import SwiftUI
import UIKit
import AVFoundation

/// Stable IDs distinct from static wallpapers (0–8), minimal and doodle
/// wallpapers (20+), and color selections (100+). Only approved loops appear.
enum PixelLiveWallpaperCatalog {
    struct Entry:Equatable{
        let id:Int
        let poster:String
        let resource:String
    }
    static let entries:[Entry] = [
        .init(id:10,poster:"LiveAuroraBorealPoster",resource:"AuroraBoreal"),
        .init(id:11,poster:"LiveRainWindowPoster",resource:"RainWindow"),
        .init(id:12,poster:"LiveFireflyForestPoster",resource:"FireflyForest"),
        .init(id:13,poster:"LiveMistWaterfallPoster",resource:"MistWaterfall")
    ]
    static var ids:[Int]{entries.map(\.id)}
    static func entry(for id:Int)->Entry?{entries.first{$0.id==id}}
    static func adjacent(_ id:Int,direction:Int)->Int{
        guard let index=ids.firstIndex(of:id),!ids.isEmpty else{return id}
        return ids[(index+direction+ids.count)%ids.count]
    }
}

/// A poster is always present, including on gallery tiles, with motion
/// enabled only in the full-size chat or preview. Respect Reduce Motion.
struct PixelLiveWallpaperSurface:View{
    let entry:PixelLiveWallpaperCatalog.Entry
    let animate:Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible=false
    var body:some View{
        GeometryReader{geo in
            ZStack{
                Image(entry.poster).resizable().scaledToFill()
                    .frame(width:geo.size.width,height:geo.size.height).clipped()
                if animate && !reduceMotion && visible && scenePhase == .active{
                    if let url=Bundle.main.url(forResource:entry.resource,withExtension:"mp4"){
                        PixelLiveWallpaperPlayer(url:url)
                            .id(entry.resource)
                            .frame(width:geo.size.width,height:geo.size.height)
                    }
                }
            }
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear{visible=true}
        .onDisappear{visible=false}
    }
}

/// AVPlayerLooper queues copies of one silent H.264 asset without seeking at
/// the seam. The host releases its queue when SwiftUI removes the wallpaper.
private struct PixelLiveWallpaperPlayer:UIViewRepresentable{
    let url:URL
    func makeUIView(context:Context)->PixelLiveWallpaperHost{
        let view=PixelLiveWallpaperHost(frame:.zero)
        view.configure(url:url)
        return view
    }
    func updateUIView(_ view:PixelLiveWallpaperHost,context:Context){
        view.configure(url:url)
    }
    static func dismantleUIView(_ view:PixelLiveWallpaperHost,coordinator:()){
        view.releasePlayer()
    }
}
private final class PixelLiveWallpaperHost:UIView{
    override class var layerClass:AnyClass{AVPlayerLayer.self}
    private var videoLayer:AVPlayerLayer{layer as! AVPlayerLayer}
    private var player:AVQueuePlayer?
    private var looper:AVPlayerLooper?
    private var configuredURL:URL?
    override init(frame:CGRect){
        super.init(frame:frame)
        isUserInteractionEnabled=false
        backgroundColor = .clear
        videoLayer.videoGravity = .resizeAspectFill
        clipsToBounds=true
    }
    required init?(coder:NSCoder){fatalError("init(coder:) has not been implemented")}
    func configure(url:URL){
        guard configuredURL != url else{return}
        releasePlayer()
        configuredURL=url
        let queue=AVQueuePlayer()
        queue.isMuted=true
        queue.volume=0
        queue.allowsExternalPlayback=false
        looper=AVPlayerLooper(player:queue,templateItem:AVPlayerItem(url:url))
        player=queue
        videoLayer.player=queue
        if window != nil{queue.play()}
    }
    override func didMoveToWindow(){
        super.didMoveToWindow()
        if window == nil{player?.pause()}
        else{player?.play()}
    }
    func releasePlayer(){
        player?.pause()
        looper?.disableLooping()
        videoLayer.player=nil
        player?.removeAllItems()
        looper=nil
        player=nil
        configuredURL=nil
    }
}
