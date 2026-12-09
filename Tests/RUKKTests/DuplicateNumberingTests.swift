import XCTest
import SwiftData
@testable import RUKK

/// Afrit reiknings á að vera drög án raðnúmers, svo eytt afrit brenni ekki númeri
/// (reglug. 505/2013: gatalaus röð).
@MainActor
final class DuplicateNumberingTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Invoice.self, LineItem.self, Contact.self, AppSettings.self, CustomStatus.self,
            configurations: config
        )
        return ModelContext(container)
    }

    func testCopyOfInvoiceGetsNoNumberAndKeepsCounter() throws {
        let context = try makeContext()
        let company = AppSettings()
        company.invoiceNumberPrefix = "00"
        context.insert(company)

        let src = Invoice.makeNext(in: context, company: company)
        src.issue()
        XCTAssertEqual(src.number, "00001")
        XCTAssertEqual(company.nextInvoiceNumber, 2)

        let copy = Invoice.makeCopy(of: src, in: context, company: company)
        XCTAssertTrue(copy.number.isEmpty)
        XCTAssertFalse(copy.isNumberLocked)
        XCTAssertEqual(copy.status, .draft)
        XCTAssertEqual(company.nextInvoiceNumber, 2)     // ekkert númer brennt

        context.delete(copy)
        let next = Invoice.makeNext(in: context, company: company)
        next.issue()
        XCTAssertEqual(next.number, "00002")              // röðin gatalaus
    }

    func testCopyOfEstimateGetsNewEstimateNumber() throws {
        let context = try makeContext()
        let company = AppSettings()
        company.invoiceNumberPrefix = "R-"
        context.insert(company)

        let est = Invoice.makeEstimate(in: context, company: company)
        let copy = Invoice.makeCopy(of: est, in: context, company: company)
        XCTAssertTrue(copy.isEstimate)
        XCTAssertEqual(copy.estimateNumber, "R-T002")
        XCTAssertEqual(company.nextInvoiceNumber, 1)
    }
}
