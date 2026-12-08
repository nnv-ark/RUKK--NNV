import Foundation
import SwiftData
import SwiftUI
import FyrirtaekiKit
import os

private let borkLog = Logger(subsystem: "is.calmail.kula", category: "bork")

/// Reikningayfirlit fyrir BORK — samningurinn býr í FyrirtaekiKit (`Reikningayfirlit`).
/// RUKK skrifar alla útgefna reikninga og kreditreikninga fyrirtækis; BORK bókar
/// þá og parar innborganir við þá.
///
/// Upphæðir hvers VSK-þreps eru nákvæmlega þær sem VSK-yfirlitið notar
/// (`EInvoiceTotals`, sama sía), svo útskattur BORK af reikningunum verður sá
/// sami og RUKK sendir VSKIL. Hreint felli — auðvelt að prófa.
enum ReikningayfirlitExporter {

    /// Yfirlit fyrirtækisins: útgefnir reikningar þess, hvorki drög né tilboð,
    /// í röð bókunardags og númers. Gjaldmiðill er ekki síaður — BORK sér
    /// reikninga í erlendri mynt og segir frá því að þeim sé sleppt.
    @MainActor
    static func yfirlit(invoices: [Invoice], company: AppSettings, kal: Calendar) -> Reikningayfirlit {
        let utgefnir = invoices
            .filter { $0.isIssued && !$0.isEstimate && $0.issuer?.id == company.id }
            .sorted { ($0.bookingDate ?? $0.issueDate, $0.number) < ($1.bookingDate ?? $1.issueDate, $1.number) }
        // Kreditreikningur vísar á númer; auðkennið finnst meðal reikninga sama fyrirtækis.
        let audkenni = Dictionary(utgefnir.filter { !$0.isCreditNote }.map { ($0.number, $0.vskilAudkenni) },
                                  uniquingKeysWith: { fyrri, _ in fyrri })
        return Reikningayfirlit(
            kennitala: company.companyNationalID,
            fyrirtaeki: company.displayName,
            reikningar: utgefnir.map { inv in
                reikningur(inv, kreditarAudkenni: inv.isCreditNote ? audkenni[inv.creditedInvoiceNumber] : nil,
                           kal: kal)
            }
        )
    }

    @MainActor
    static func reikningur(_ inv: Invoice, kreditarAudkenni: String?, kal: Calendar) -> Reikningayfirlit.Reikningur {
        let threp = EInvoiceTotals(invoice: inv).subtotals
            .filter { $0.base != 0 || $0.tax != 0 }
            .map { Reikningayfirlit.Threp(threp: VskSummaryExporter.threpTala($0.rate), netto: $0.base, vsk: $0.tax) }
        let kaupandi = inv.recipient
        let kennitala = kaupandi?.nationalID.trimmingCharacters(in: .whitespaces) ?? ""
        let kreditar = inv.creditedInvoiceNumber.trimmingCharacters(in: .whitespaces)
        return Reikningayfirlit.Reikningur(
            audkenni: inv.vskilAudkenni,
            numer: inv.number,
            kreditreikningur: inv.isCreditNote,
            kreditarNumer: inv.isCreditNote && !kreditar.isEmpty ? kreditar : nil,
            kreditarAudkenni: kreditarAudkenni.flatMap { $0.isEmpty ? nil : $0 },
            utgafudagur: VskSummaryExporter.isoDagur(inv.issueDate, kal: kal),
            bokunardagur: VskSummaryExporter.isoDagur(inv.bookingDate ?? inv.issueDate, kal: kal),
            gjalddagi: inv.dueDate.map { VskSummaryExporter.isoDagur($0, kal: kal) },
            vidskiptavinur: .init(nafn: kaupandi.map { $0.company.isEmpty ? $0.name : $0.company } ?? "",
                                  kennitala: kennitala.isEmpty ? nil : kennitala),
            gjaldmidill: inv.currencyCode,
            stada: stada(inv.status),
            threp: threp,
            samtala: Reikningayfirlit.Samtala(threp: threp)
        )
    }

    /// Staða RUKK á vírnum. BORK bókar greiðslur eftir bankanum, ekki eftir
    /// þessu; aðeins „Hætt við“ breytir bókhaldinu (tillaga um bakfærslu).
    /// Endurgreiddur reikningur var greiddur — endurgreiðslan er sín eigin hreyfing.
    static func stada(_ status: InvoiceStatus) -> Reikningayfirlit.Stada {
        switch status {
        case .paid, .refunded: .greitt
        case .cancelled: .haettVid
        case .draft, .sent, .overdue: .sent
        }
    }
}

/// Sjálfvirkt reikningayfirlit til BORK: í hvert sinn sem gögn RUKK eru vistuð
/// er yfirlit hvers fyrirtækis endurreiknað og skrifað í sameign FELAG
/// (`_bork-reikningar-<kt>.json`), sama leið og VSK-yfirlitið fer til VSKIL.
/// Skráin er aðeins skrifuð þegar innihaldið breytist, svo BORK les hana ekki
/// að óþörfu.
enum BorkAutoExport {

    /// Skrifar yfirlit hvers fyrirtækis með kennitölu í `mappa` og skilar
    /// slóðum skránna sem breyttust. Fyrirtæki án kennitölu fær enga skrá —
    /// enginn veit þá hverjum hún tilheyrir.
    @MainActor
    @discardableResult
    static func exportAll(in context: ModelContext, to mappa: URL?, kal: Calendar) throws -> [URL] {
        guard let mappa else { return [] }
        let companies = try context.fetch(FetchDescriptor<AppSettings>())
        let invoices = try context.fetch(FetchDescriptor<Invoice>())
        VskSummaryExporter.tryggjaAudkenni(invoices: invoices, expenses: [], in: context)
        var skrifadar: [URL] = []
        for company in companies {
            guard let nafn = Reikningayfirlit.skraarheiti(kennitala: company.companyNationalID) else { continue }
            let gogn = try ReikningayfirlitExporter.yfirlit(invoices: invoices, company: company, kal: kal)
                .jsonEncoded()
            let slod = mappa.appendingPathComponent(nafn)
            guard FileManager.default.contents(atPath: slod.path) != gogn else { continue }
            try gogn.write(to: slod, options: .atomic)
            skrifadar.append(slod)
        }
        return skrifadar
    }

    /// Kveikjan úr viðmótinu: skrifar í sameignina. Villa er skráð en stöðvar
    /// ekkert — næsta vistun reynir aftur.
    @MainActor
    static func invoicesChanged(in context: ModelContext) {
        #if DEBUG
        // Sýnigögn eiga aldrei erindi í raunverulega sameign.
        if Demo.isActive { return }
        #endif
        do {
            try exportAll(in: context, to: Sameign.skiptimappa, kal: .current)
        } catch {
            borkLog.error("Reikningayfirlit til BORK mistókst: \(error, privacy: .public)")
        }
    }
}

extension View {
    /// Reikningayfirlit til BORK: skrifað í ræsingu og eftir hverja vistun.
    func borkAutoExport() -> some View { modifier(BorkAutoExportTrigger()) }
}

/// Bíður þar til vistanir þagna (sjálfvirk vistun kemur í hrinum) og skrifar
/// svo yfirlitið einu sinni.
private struct BorkAutoExportTrigger: ViewModifier {
    @Environment(\.modelContext) private var context
    @State private var bid: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .task { BorkAutoExport.invoicesChanged(in: context) }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
                bid?.cancel()
                bid = Task {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    BorkAutoExport.invoicesChanged(in: context)
                }
            }
    }
}
