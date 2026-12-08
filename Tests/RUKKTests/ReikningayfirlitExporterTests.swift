import XCTest
import SwiftData
import FyrirtaekiKit
@testable import RUKK

/// Reikningayfirlit fyrir BORK: hvaða reikningar fara, upphæðir á hverju
/// VSK-þrepi (eins og VSK-yfirlitið), kreditreikningar og skrifin í Sameign.
@MainActor
final class ReikningayfirlitExporterTests: XCTestCase {

    private var kal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Atlantic/Reykjavik")!
        return c
    }

    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Invoice.self, LineItem.self, Contact.self, AppSettings.self, CustomStatus.self, Expense.self,
            configurations: config
        )
        return ModelContext(container)
    }

    private func company(_ context: ModelContext, kt: String = "4702221580") -> AppSettings {
        let c = AppSettings()
        c.companyName = "Próf ehf."
        c.companyNationalID = kt
        context.insert(c)
        return c
    }

    private func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.calendar = kal
        f.timeZone = kal.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)!
    }

    /// Útgefinn reikningur með línum (magn, einingaverð, VSK-þrep).
    @discardableResult
    private func reikningur(_ context: ModelContext, fyrirtaeki: AppSettings, numer: String,
                            dagur: String = "2026-03-10", gjaldmidill: String = "ISK",
                            afslattur: Decimal = 0, kaupandi: Contact? = nil,
                            linur: [(Decimal, Decimal, Decimal)] = [(1, 100_000, 24)]) -> Invoice {
        let inv = Invoice(number: numer, currencyCode: gjaldmidill, taxRate: 24)
        inv.issuer = fyrirtaeki
        inv.recipient = kaupandi
        inv.isNumberLocked = true
        inv.status = .sent
        inv.issueDate = date(dagur)
        inv.bookingDate = date(dagur)
        inv.dueDate = kal.date(byAdding: .day, value: 14, to: date(dagur))
        inv.discountAmount = afslattur
        context.insert(inv)
        for (i, (magn, verd, threp)) in linur.enumerated() {
            let li = LineItem(description: "Verk \(i)", quantity: magn, unitPrice: verd, taxRate: threp, order: i)
            li.invoice = inv
            inv.lineItems.append(li)
            context.insert(li)
        }
        return inv
    }

    private func yfirlit(_ context: ModelContext, _ fyrirtaeki: AppSettings) throws -> Reikningayfirlit {
        let invoices = try context.fetch(FetchDescriptor<Invoice>())
        VskSummaryExporter.tryggjaAudkenni(invoices: invoices, expenses: [], in: context)
        return ReikningayfirlitExporter.yfirlit(invoices: invoices, company: fyrirtaeki, kal: kal)
    }

    // MARK: - Hvaða reikningar

    func testAðeinsÚtgefnirReikningarFyrirtækisins() throws {
        let context = try makeContext()
        let a = company(context)
        let b = company(context, kt: "5501692079")
        reikningur(context, fyrirtaeki: a, numer: "001")
        let drog = reikningur(context, fyrirtaeki: a, numer: "")
        drog.isNumberLocked = false
        drog.status = .draft
        let tilbod = reikningur(context, fyrirtaeki: a, numer: "")
        tilbod.isEstimate = true
        tilbod.estimateNumber = "T001"
        reikningur(context, fyrirtaeki: b, numer: "001")

        let y = try yfirlit(context, a)
        XCTAssertEqual(y.tegund, "RUKK-REIKNINGAR")
        XCTAssertEqual(y.utgafa, 1)
        XCTAssertEqual(y.kennitala, "4702221580")
        XCTAssertEqual(y.fyrirtaeki, "Próf ehf.")
        XCTAssertEqual(y.reikningar.map(\.numer), ["001"], "drög, tilboð og annað fyrirtæki fara ekki")
    }

    func testReikningurBerUpplýsingarnar() throws {
        let context = try makeContext()
        let a = company(context)
        let kaupandi = Contact(name: "Jón Jónsson", company: "Kaupandi ehf.", nationalID: "0101302129")
        context.insert(kaupandi)
        let inv = reikningur(context, fyrirtaeki: a, numer: "R-007", dagur: "2026-05-04", kaupandi: kaupandi)
        inv.issueDate = date("2026-05-02")

        let r = try XCTUnwrap(try yfirlit(context, a).reikningar.first)
        XCTAssertEqual(r.audkenni, inv.vskilAudkenni)
        XCTAssertFalse(r.audkenni.isEmpty)
        XCTAssertEqual(r.numer, "R-007")
        XCTAssertEqual(r.utgafudagur, "2026-05-02")
        XCTAssertEqual(r.bokunardagur, "2026-05-04")
        XCTAssertEqual(r.gjalddagi, "2026-05-18")
        XCTAssertEqual(r.vidskiptavinur, .init(nafn: "Kaupandi ehf.", kennitala: "0101302129"))
        XCTAssertEqual(r.gjaldmidill, "ISK")
        XCTAssertEqual(r.stada, .sent)
        XCTAssertFalse(r.kreditreikningur)
        XCTAssertNil(r.kreditarNumer)
        XCTAssertEqual(r.threp, [.init(threp: 24, netto: 100_000, vsk: 24_000)])
        XCTAssertEqual(r.samtala, .init(netto: 100_000, vsk: 24_000, samtals: 124_000))
    }

    func testAuðkenniðHelstÞóttReikningurBreytist() throws {
        let context = try makeContext()
        let a = company(context)
        let inv = reikningur(context, fyrirtaeki: a, numer: "001")
        let fyrst = try XCTUnwrap(try yfirlit(context, a).reikningar.first?.audkenni)
        inv.orderedItems[0].unitPrice = 90_000
        inv.status = .paid
        let svo = try XCTUnwrap(try yfirlit(context, a).reikningar.first)
        XCTAssertEqual(svo.audkenni, fyrst)
        XCTAssertEqual(svo.samtala.samtals, 111_600)
        XCTAssertEqual(svo.stada, .greitt)
    }

    func testStaðaÁVírnum() {
        XCTAssertEqual(ReikningayfirlitExporter.stada(.sent), .sent)
        XCTAssertEqual(ReikningayfirlitExporter.stada(.overdue), .sent)
        XCTAssertEqual(ReikningayfirlitExporter.stada(.draft), .sent, "útgefinn reikningur settur aftur í drög er samt útgefinn")
        XCTAssertEqual(ReikningayfirlitExporter.stada(.paid), .greitt)
        XCTAssertEqual(ReikningayfirlitExporter.stada(.refunded), .greitt)
        XCTAssertEqual(ReikningayfirlitExporter.stada(.cancelled), .haettVid)
    }

    func testErlendMyntFerMeðOgErMerkt() throws {
        let context = try makeContext()
        let a = company(context)
        reikningur(context, fyrirtaeki: a, numer: "001", gjaldmidill: "EUR", linur: [(1, 2_500, 0)])
        let r = try XCTUnwrap(try yfirlit(context, a).reikningar.first)
        XCTAssertEqual(r.gjaldmidill, "EUR", "BORK sleppir henni og segir frá því")
    }

    // MARK: - Upphæðir

    /// Mörg þrep, afsláttur og aurar: hver röð er nákvæmlega röð VSK-yfirlitsins
    /// fyrir sama reikning, svo útskattur BORK verður sá sami og VSKIL fær frá RUKK.
    func testÞrepAfslátturOgNámundunEinsOgVskYfirlitið() throws {
        let context = try makeContext()
        let a = company(context)
        a.companyVATNumber = "101078"
        reikningur(context, fyrirtaeki: a, numer: "001", dagur: "2026-03-10", afslattur: Decimal(string: "7.5")!,
                   linur: [(3, Decimal(string: "3333.333")!, 24), (1, Decimal(string: "45454.55")!, 11),
                           (2, Decimal(string: "499.995")!, 0), (1, Decimal(string: "0.01")!, 24)])
        reikningur(context, fyrirtaeki: a, numer: "002", dagur: "2026-04-05",
                   linur: [(Decimal(string: "1.5")!, Decimal(string: "13008.13")!, 24)])

        let y = try yfirlit(context, a)
        let invoices = try context.fetch(FetchDescriptor<Invoice>())
        let vsk = VskSummaryExporter.payload(invoices: invoices, expenses: [], company: a,
                                             ar: 2026, timabilNr: 2, kal: kal)
        let radir = y.reikningar.flatMap { r in r.threp.map { (r.audkenni + "#\($0.threp)", $0.threp, $0.netto, $0.vsk) } }
        XCTAssertEqual(radir.count, vsk.sala.count)
        for (rod, sala) in zip(radir, vsk.sala) {
            XCTAssertEqual(rod.0, sala.audkenni)
            XCTAssertEqual(rod.1, sala.threp)
            XCTAssertEqual(rod.2, sala.netto, sala.audkenni)
            XCTAssertEqual(rod.3, sala.vsk, sala.audkenni)
        }
        // Samtala allra reikninga = sala VSK-yfirlitsins, svæði fyrir svæði.
        let summa = VskSummaryExporter.samtala(sala: radir.map {
            .init(lysing: "", threp: $0.1, netto: $0.2, vsk: $0.3, audkenni: $0.0, dagsetning: "")
        }, innkaup: [])
        XCTAssertEqual(summa.velta24, vsk.samtala.velta24)
        XCTAssertEqual(summa.velta11, vsk.samtala.velta11)
        XCTAssertEqual(summa.undanthegin, vsk.samtala.undanthegin)
        XCTAssertEqual(summa.utskattur24, vsk.samtala.utskattur24)
        XCTAssertEqual(summa.utskattur11, vsk.samtala.utskattur11)

        // Hver upphæð í heilum aurum og samtalan summa þrepanna.
        for r in y.reikningar {
            XCTAssertEqual(r.samtala, Reikningayfirlit.Samtala(threp: r.threp))
            for t in r.threp {
                XCTAssertEqual(t.netto, t.netto.roundedMoney)
                XCTAssertEqual(t.vsk, t.vsk.roundedMoney)
            }
        }
        // Samtals með VSK = upphæðin á rafræna reikningnum.
        let fyrsti = try XCTUnwrap(invoices.first { $0.number == "001" })
        XCTAssertEqual(y.reikningar[0].samtala.samtals, EInvoiceTotals(invoice: fyrsti).taxInclusive)
    }

    func testKreditreikningurMeðMínusOgVísarÁUpprunann() throws {
        let context = try makeContext()
        let a = company(context)
        let upphaflegur = reikningur(context, fyrirtaeki: a, numer: "001",
                                     linur: [(1, 100_000, 24), (2, 10_000, 0)])
        let kredit = Invoice.makeCreditNote(for: upphaflegur, in: context)
        kredit.number = "002"
        kredit.isNumberLocked = true
        kredit.status = .sent
        kredit.issueDate = date("2026-03-20")
        kredit.bookingDate = date("2026-03-20")

        let y = try yfirlit(context, a)
        XCTAssertEqual(y.reikningar.map(\.numer), ["001", "002"])
        let k = y.reikningar[1]
        XCTAssertTrue(k.kreditreikningur)
        XCTAssertEqual(k.kreditarNumer, "001")
        XCTAssertEqual(k.kreditarAudkenni, y.reikningar[0].audkenni)
        XCTAssertEqual(k.threp, [.init(threp: 0, netto: -20_000, vsk: 0), .init(threp: 24, netto: -100_000, vsk: -24_000)])
        XCTAssertEqual(k.samtala.samtals, -y.reikningar[0].samtala.samtals)
    }

    // MARK: - Skrifin

    func testExportAllSkrifarSkráHversFyrirtækisOgAðeinsVidBreytingu() throws {
        let context = try makeContext()
        let a = company(context)
        let anKennitolu = company(context, kt: "")
        let inv = reikningur(context, fyrirtaeki: a, numer: "001")
        reikningur(context, fyrirtaeki: anKennitolu, numer: "001")
        let mappa = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: mappa, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: mappa) }

        let skrifadar = try BorkAutoExport.exportAll(in: context, to: mappa, kal: kal)
        XCTAssertEqual(skrifadar.map(\.lastPathComponent), ["_bork-reikningar-4702221580.json"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: mappa.path).count, 1,
                       "fyrirtæki án kennitölu fær enga skrá")
        let lesid = try Reikningayfirlit.decode(try Data(contentsOf: skrifadar[0]))
        XCTAssertEqual(lesid.reikningar.map(\.numer), ["001"])
        XCTAssertNil(YfirlitSkra(nafn: skrifadar[0].lastPathComponent, mappa: mappa),
                     "VSKIL má aldrei taka skrána fyrir VSK-yfirlit")

        XCTAssertEqual(try BorkAutoExport.exportAll(in: context, to: mappa, kal: kal), [], "óbreytt: ekki skrifað aftur")

        inv.status = .cancelled
        XCTAssertEqual(try BorkAutoExport.exportAll(in: context, to: mappa, kal: kal).count, 1)
        XCTAssertEqual(try Reikningayfirlit.decode(try Data(contentsOf: skrifadar[0])).reikningar.first?.stada, .haettVid)
    }

    func testEnginMappaEngarSkrár() throws {
        let context = try makeContext()
        reikningur(context, fyrirtaeki: company(context), numer: "001")
        XCTAssertEqual(try BorkAutoExport.exportAll(in: context, to: nil, kal: kal), [])
    }
}
