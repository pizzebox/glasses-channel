import AVFoundation
@testable import GlassesChannel
import XCTest

final class LogicTests: XCTestCase {
    func testYesOrNoUnderstandsSpokenAnswers() {
        XCTAssertEqual(Assistant.yesOrNo("Oui"), true)
        XCTAssertEqual(Assistant.yesOrNo("oui vas-y"), true)
        XCTAssertEqual(Assistant.yesOrNo("D'accord."), true)
        XCTAssertEqual(Assistant.yesOrNo("D’accord"), true) // curly apostrophe from dictation
        XCTAssertEqual(Assistant.yesOrNo("OK"), true)
        XCTAssertEqual(Assistant.yesOrNo("Non"), false)
        XCTAssertEqual(Assistant.yesOrNo("non, annule"), false)
        XCTAssertEqual(Assistant.yesOrNo("oui... non, refuse"), false) // any "no" wins
        XCTAssertNil(Assistant.yesOrNo("peut-être"))
        XCTAssertNil(Assistant.yesOrNo(""))
        XCTAssertNil(Assistant.yesOrNo("ouin")) // a word containing "oui" is not "oui"
    }

    func testYesOrNoUnderstandsEnglish() {
        for text in ["Yes", "Yeah.", "yep", "Sure", "approve", "allow it", "Okay, go"] {
            XCTAssertEqual(Assistant.yesOrNo(text), true, text)
        }
        for text in ["No", "nope", "deny", "Cancel that", "yeah, no", "sure... no, cancel", "don't allow it", "don’t allow it", "do not approve"] {
            XCTAssertEqual(Assistant.yesOrNo(text), false, text) // any "no" wins
        }
        XCTAssertNil(Assistant.yesOrNo("maybe"))
        XCTAssertNil(Assistant.yesOrNo("I know")) // a word containing "no" is not "no"
    }

    func testChimesAsSoonAsClaudeIsCalled() {
        for text in ["Claude", "Hey Claude", "Claude, what time", "It is late. Claude"] {
            XCTAssertTrue(WakeWord.isCalled(in: text), text)
        }
        for text in ["my friend Claude", "it is in the cloud", "what time is it", ""] {
            XCTAssertFalse(WakeWord.isCalled(in: text), text)
        }
    }

    func testEnglishPhotoWords() {
        for text in ["Look, what is this?", "describe the room", "what's in front of me?", "what am I looking at?", "what color is it?",
                     "identify that plant", "what kind of bird is that?", "what are these?", "What are those?"] {
            XCTAssertTrue(WakeWord.wantsPhoto(text), text)
        }
        for text in ["what time is it in Tokyo?", "what changed most recently in my project?", "make a file that says hello", "tell me a joke"] {
            XCTAssertFalse(WakeWord.wantsPhoto(text), text)
        }
    }

    func testWakeWordFindsWhatIsForClaude() {
        XCTAssertEqual(WakeWord.question(in: "Claude, quelle heure est-il ?"), "quelle heure est-il ?")
        XCTAssertEqual(WakeWord.question(in: "Hé Claude regarde ça"), "regarde ça")
        XCTAssertEqual(WakeWord.question(in: "Il fait beau. Claude, qui es-tu ?"), "qui es-tu ?")
        XCTAssertEqual(WakeWord.question(in: "Quelle heure est-il, Claude ?"), "Quelle heure est-il")
        XCTAssertEqual(WakeWord.question(in: "Claude."), "")
        XCTAssertEqual(WakeWord.question(in: "Hey Claude"), "")
        XCTAssertNil(WakeWord.question(in: "mon ami Claude est parti"))
        XCTAssertNil(WakeWord.question(in: "c'est dans le cloud"))
        XCTAssertNil(WakeWord.question(in: "bonjour tout le monde"))
    }

    func testPhotoOnlyForWhatTheUserSees() {
        for text in ["Regarde ça", "c'est quoi ça ?", "Qu'est-ce que tu vois ?", "Qu’est-ce que c’est ?", "décris la pièce", "what's this?"] {
            XCTAssertTrue(WakeWord.wantsPhoto(text), text)
        }
        for text in ["quelle heure est-il ?", "raconte une blague", "ça va ?"] {
            XCTAssertFalse(WakeWord.wantsPhoto(text), text)
        }
    }

    func testEchoIgnoresShortAnswers() {
        XCTAssertTrue(WakeWord.isEcho("il fait beau aujourd'hui", of: "Oui, il fait très beau aujourd'hui."))
        XCTAssertFalse(WakeWord.isEcho("oui", of: "Oui ou non ?"))
        XCTAssertFalse(WakeWord.isEcho("et demain à Paris", of: "Il fait beau aujourd'hui."))
    }

    func testAPIRequestCarriesTheConversationAndThePhoto() throws {
        let body = ClaudeAPI.body(question: "Regarde, c'est quoi ?", photo: Data([1, 2, 3]),
                                  turns: [ClaudeAPI.Turn(question: "Salut", answer: "Bonjour.")], model: .haiku, now: Date())
        XCTAssertTrue(JSONSerialization.isValidJSONObject(body))
        XCTAssertEqual(body["model"] as? String, "claude-haiku-5-5")
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.compactMap { $0["role"] as? String }, ["user", "assistant", "user"])
        let content = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        XCTAssertEqual(content.compactMap { $0["type"] as? String }, ["image", "text"])
        XCTAssertEqual((content[0]["source"] as? [String: Any])?["data"] as? String, "AQID")
    }

    func testAPIAnswerIsTheTextAfterTheLastSearch() {
        let content: [[String: Any]] = [
            ["type": "thinking", "thinking": ""], ["type": "text", "text": "Je cherche."],
            ["type": "server_tool_use"], ["type": "web_search_tool_result"],
            ["type": "text", "text": "Il fait "], ["type": "text", "text": "douze degrés."],
        ]
        XCTAssertEqual(ClaudeAPI.answer(in: content), "Il fait douze degrés.")
        XCTAssertEqual(ClaudeAPI.answer(in: [["type": "thinking", "thinking": ""]]), "")
    }

    @MainActor
    func testToneIsAPlayableSound() throws {
        XCTAssertEqual(try AVAudioPlayer(data: AudioSession.tone(880, seconds: 0.5)).duration, 0.5, accuracy: 0.01)
        XCTAssertEqual(try AVAudioPlayer(data: AudioSession.tone(880, seconds: 0.1, after: 0.4)).duration, 0.5, accuracy: 0.01)
    }

    func testSpokenTextDropsMarkdown() {
        XCTAssertEqual(Speaker.spoken("**Attention** : c'est `chaud`"), "Attention : c'est chaud")
        XCTAssertEqual(Speaker.spoken("Voir [la doc](https://example.com) ici"), "Voir la doc ici")
        XCTAssertEqual(Speaker.spoken("- un\n- deux"), "un\ndeux")
        XCTAssertEqual(Speaker.spoken("# Titre"), "Titre")
        XCTAssertEqual(Speaker.spoken("Lien : https://example.com/x"), "Lien :")
    }

    func testServerURLParsing() {
        XCTAssertNotNil(Settings.parseServerURL("wss://pc.example.ts.net/ws"))
        XCTAssertNotNil(Settings.parseServerURL("  ws://127.0.0.1:18790/ws \n"))
        XCTAssertNil(Settings.parseServerURL("https://pc.example.ts.net/ws"))
        XCTAssertNil(Settings.parseServerURL("pc.example.ts.net"))
        XCTAssertNil(Settings.parseServerURL("wss://"))
        XCTAssertNil(Settings.parseServerURL(""))
    }

    func testPairingLinkFromTheQRCode() throws {
        // Same shape as server/src/pairing.ts (checked there by protocol.test.ts).
        let token = String(repeating: "x", count: 43)
        let link = try XCTUnwrap(URL(string: "glasseschannel://pair?url=wss%3A%2F%2Fpc.example.ts.net%2Fws&token=\(token)"))
        XCTAssertTrue(Pairing.isPairingLink(link))
        XCTAssertEqual(Pairing.parse(link), Pairing.Result(serverURL: "wss://pc.example.ts.net/ws", token: token))
    }

    func testPairingRejectsBadLinks() throws {
        let short = try XCTUnwrap(URL(string: "glasseschannel://pair?url=wss%3A%2F%2Fpc%2Fws&token=abc"))
        XCTAssertNil(Pairing.parse(short))
        let http = try XCTUnwrap(URL(string: "glasseschannel://pair?url=https%3A%2F%2Fpc%2Fws&token=\(String(repeating: "y", count: 40))"))
        XCTAssertNil(Pairing.parse(http))
        // Meta AI's callback uses the same scheme but is not a pairing link.
        let meta = try XCTUnwrap(URL(string: "glasseschannel://?metaWearablesAction=register"))
        XCTAssertFalse(Pairing.isPairingLink(meta))
    }
}
