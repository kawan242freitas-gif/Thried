import Foundation
import UIKit
import ImageIO

/// A bounded image cache for previews/avatars. Keys compare the actual bytes,
/// not a mutable message ID, so edits immediately render the new image.
enum PixelImageCache{
    private final class Key:NSObject{
        let bytes:NSData
        let pixels:Int
        init(_ data:Data,_ pixels:Int){bytes=data as NSData;self.pixels=pixels}
        override var hash:Int{bytes.hash ^ pixels}
        override func isEqual(_ object:Any?)->Bool{
            guard let other=object as? Key else{return false}
            return pixels==other.pixels && bytes.isEqual(other.bytes)
        }
    }
    private static let cache:NSCache<Key,UIImage>={
        let value=NSCache<Key,UIImage>();value.countLimit=120;value.totalCostLimit=32*1024*1024
        _ = NotificationCenter.default.addObserver(forName:UIApplication.didReceiveMemoryWarningNotification,object:nil,queue:nil){_ in value.removeAllObjects()}
        return value
    }()
    static func image(_ data:Data,maxPixels:Int=1200)->UIImage?{
        let pixels=max(64,min(2048,maxPixels))
        let key=Key(data,pixels)
        if let cached=cache.object(forKey:key){return cached}
        guard let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceShouldCacheImmediately:true,
                kCGImageSourceThumbnailMaxPixelSize:pixels
              ] as CFDictionary) else{return nil}
        let result=UIImage(cgImage:thumb)
        cache.setObject(result,forKey:key,cost:data.count+thumb.bytesPerRow*thumb.height)
        return result
    }
    private static let aspectCache:NSCache<NSData,NSNumber>={
        let value=NSCache<NSData,NSNumber>();value.countLimit=120;value.totalCostLimit=8*1024*1024
        _ = NotificationCenter.default.addObserver(forName:UIApplication.didReceiveMemoryWarningNotification,object:nil,queue:nil){_ in value.removeAllObjects()}
        return value
    }()
    /// Obtain original, orientation-corrected dimensions without pixel decoding.
    static func aspect(_ data:Data)->CGFloat?{
        let key=data as NSData
        if let cached=aspectCache.object(forKey:key){return CGFloat(cached.doubleValue)}
        guard let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h=(props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,w>0,h>0 else{return nil}
        let orientation=(props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let ratio=(5...8).contains(orientation) ? h/w:w/h
        aspectCache.setObject(NSNumber(value:ratio),forKey:key,cost:data.count)
        return CGFloat(ratio)
    }
}
