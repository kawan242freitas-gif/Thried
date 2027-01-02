#if os(iOS) && canImport(XCTest)
import XCTest

/// Run in a UI Testing bundle targeting PixelMessenger on a clean simulator.
/// These tests long-press the actual SwiftUI context menu. No store injection,
/// menu action, authentication or preview-specific launch flag is required.
final class ChatPeekMenuUITests:XCTestCase{
    @MainActor private func element(_ app:XCUIApplication,label:String)->XCUIElement{
        app.descendants(matching:.any).matching(NSPredicate(format:"label BEGINSWITH %@",label)).firstMatch
    }

    @MainActor private func checkPeek(_ app:XCUIApplication,name:String,archiveAction:String){
        let row=element(app,label:name)
        for _ in 0..<5{
            if row.waitForExistence(timeout:1),row.isHittable{break}
            app.swipeUp()
        }
        guard row.isHittable else{XCTFail("Missing fixture \(name)");return}
        row.press(forDuration:0.8)
        let preview=app.descendants(matching:.any)["chat.peek.content"]
        XCTAssertTrue(preview.waitForExistence(timeout:4),"Missing native preview for \(name)")
        XCTAssertEqual(preview.label,"Prévia da conversa com "+name)
        XCTAssertTrue(element(app,label:archiveAction).waitForExistence(timeout:2))
        XCTAssertFalse(app.descendants(matching:.any)["chat.peek.locked"].exists)
        XCTAssertFalse(app.descendants(matching:.any)["chat.peek.layout"].exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    @MainActor func testMainListAndResume(){
        let app=XCUIApplication()
        app.launch()
        checkPeek(app,name:"Luna Ribeiro",archiveAction:"Arquivar")
        XCTAssertTrue(element(app,label:"Marcar como lida").exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.wait(for:.runningForeground,timeout:5))
        if app.descendants(matching:.any)["chat.peek.content"].exists{
            app.coordinate(withNormalizedOffset:CGVector(dx:0.02,dy:0.08)).tap()
        }
        checkPeek(app,name:"Luna Ribeiro",archiveAction:"Arquivar")
        XCTAssertTrue(element(app,label:"Marcar como lida").exists)
    }

    @MainActor func testArchivedList(){
        let app=XCUIApplication()
        app.launch()
        let archives=element(app,label:"Arquivadas")
        XCTAssertTrue(archives.waitForExistence(timeout:5))
        archives.tap()
        checkPeek(app,name:"Rafa Mendes",archiveAction:"Desarquivar")
    }
}
#endif
