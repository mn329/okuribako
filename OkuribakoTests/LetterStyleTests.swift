import Foundation
import Testing
@testable import Okuribako

struct LetterStyleTests {
    private let style = LetterStyle(paper: .night, font: .round, effect: .snow)

    @Test func roundTrips() throws {
        #expect(try JSONDecoder().decode(LetterStyle.self, from: JSONEncoder().encode(style)) == style)
        #expect(LetterStyle(fields: style.fields) == style)
    }

    /// 新しいアプリで増えた選択肢が届いても、箱は開けられる
    @Test func unknownChoicesFallBack() {
        #expect(LetterStyle(fields: ["paper": "marble", "font": "round", "effect": "fireworks"]) == LetterStyle(font: .round))
        #expect(LetterStyle(fields: [:]) == LetterStyle())
    }

    /// 前の版で保存した箱が読めなくなると、一覧がまるごと消えたように見える
    @Test func boxesSavedBeforeStylesStillLoad() throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(makeBox())) as? [String: Any])
        json["letter"] = nil
        let box = try JSONDecoder().decode(Box.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(box.letter == nil)
    }

    @Test func templatesBringTheirOwnMood() throws {
        let now = date("2026-12-22T10:00:00+09:00")
        let christmas = try #require(BoxTemplate.all.first { $0.name == "クリスマス" })
        let draft = christmas.apply(to: BoxDraft(openDate: now), replacing: nil, now: now, calendar: tokyo)
        #expect(draft.letter.effect == .snow)
        #expect(BoxTemplate.all.allSatisfy { $0.letter.effect != .none })
    }

    @Test func travelsInTheFile() throws {
        var box = makeBox()
        box.letter = style
        let file = try OkuribakoFile.decode(OkuribakoFile(box: box, photoJPEG: nil).encoded())
        #expect(file.letter == style)
        // 飾りが無くても読めるので、古いアプリでも開ける形式のまま
        #expect(file.schemaVersion == 1)
    }

    /// 古いアプリは知らない色を「壊れたファイル」と言うので、版を上げて「更新してください」と伝える
    @Test(arguments: [(BoxColor.black, 2), (.pink, 2), (.red, 1), (.purple, 1)])
    func newColorsNeedTheNewFormat(color: BoxColor, version: Int) {
        var box = makeBox()
        box.color = color
        #expect(OkuribakoFile(box: box, photoJPEG: nil).schemaVersion == version)
    }
}

struct EffectFieldTests {
    private let kinds = OpeningEffect.allCases.filter { $0 != .none }

    @Test func startsEmptyThenFillsThenStops() {
        for effect in kinds {
            let field = EffectField(effect: effect)
            #expect(field.particles(at: 0).isEmpty, "\(effect)")
            #expect(field.particles(at: 8).count > 10, "\(effect)")
            #expect(field.particles(at: field.duration).isEmpty, "\(effect)")
        }
        #expect(EffectField(effect: .none).particles(at: 8).isEmpty)
    }

    /// 画面の途中に突然現れたり、途中で消えたりしない
    @Test func movesWithoutJumps() {
        for effect in kinds {
            let field = EffectField(effect: effect)
            var previous: [Int: EffectField.Particle] = [:]
            for step in 0...Int(field.duration * 60) {
                let now = Dictionary(uniqueKeysWithValues: field.particles(at: Double(step) / 60).map { ($0.id, $0) })
                for (id, particle) in now {
                    if let before = previous[id] {
                        #expect(abs(particle.x - before.x) < 0.02 && abs(particle.y - before.y) < 0.02, "\(effect)")
                    } else {
                        #expect(isHidden(particle), "\(effect) が途中に現れた")
                    }
                }
                for (id, particle) in previous where now[id] == nil { #expect(isHidden(particle), "\(effect) が途中で消えた") }
                previous = now
            }
        }
    }

    private func isHidden(_ particle: EffectField.Particle) -> Bool {
        particle.opacity < 0.1 || particle.y < -0.04 || particle.y > 1.04
    }

    @Test func snowFallsAndHeartsRise() throws {
        for (effect, falls) in [(OpeningEffect.snow, true), (.petals, true), (.confetti, true), (.hearts, false)] {
            let field = EffectField(effect: effect)
            let before = try #require(field.particles(at: 6).first)
            let after = try #require(field.particles(at: 6.05).first { $0.id == before.id })
            #expect((after.y > before.y) == falls, "\(effect)")
        }
    }
}
