import Foundation
import Contacts

/// Result of one explicitly requested native contact save. No address book
/// contents, contact identifiers, lookup results or raw framework errors are
/// returned to the caller, persisted, or transmitted by this helper.
enum PixelDeviceContactResult: Equatable, Sendable {
    case created
    case alreadyExists
    case possibleMatch
    case permissionDenied
    case permissionRestricted
    case limitedAccess
    case invalidContact
    case failed
    case cancelled

    var succeeded: Bool {
        self == .created || self == .alreadyExists
    }

    var message: String {
        switch self {
        case .created:
            return "Contato salvo no app Contatos deste dispositivo."
        case .alreadyExists:
            return "Esse número já está salvo no app Contatos. Nenhum dado do contato existente foi alterado."
        case .possibleMatch:
            return "O app Contatos retornou um número semelhante. Para evitar duplicatas, nenhuma entrada foi criada ou alterada."
        case .permissionDenied:
            return "O acesso aos Contatos não foi autorizado. Você pode mudar a permissão nos Ajustes do iPhone ou manter o contato apenas no Pixel."
        case .permissionRestricted:
            return "O acesso aos Contatos está restrito neste dispositivo. Nenhum contato foi criado ou alterado no iPhone."
        case .limitedAccess:
            return "O iPhone concedeu acesso limitado aos Contatos. Não foi possível confirmar se o número já existe fora dos contatos permitidos, por isso nenhuma entrada nova foi criada. O acesso limitado pode ser mantido; se desejar, adicione o número manualmente no app Contatos."
        case .invalidContact:
            return "Informe um nome e um número internacional válido para salvar também no app Contatos."
        case .failed:
            return "Não foi possível concluir a operação no app Contatos. Nenhum contato existente foi alterado."
        case .cancelled:
            return "A operação no app Contatos foi cancelada."
        }
    }
}

/// One-contact, on-device synchronization. Invoke only after a person
/// explicitly enables "Sincronizar contato com o dispositivo" and taps Save.
/// It deliberately does not import the address book, perform background
/// synchronization, read unrelated fields, or overwrite existing contacts.
enum PixelDeviceContacts {
    // Serializing the short lookup/write operation prevents two simultaneous
    // explicit saves in Pixel from creating duplicates with one another.
    private static let queue=DispatchQueue(label:"com.pixel.device-contact-save",qos:.userInitiated)
    private static let asciiDigits=Set("0123456789")
    private static let separators=Set("+ -().\u{00a0}\u{202f}")

    /// Compare complete normalized digit strings only. Never match the last
    /// few digits, strip country codes, or infer a country for an old entry.
    static func normalizedPhone(_ value:String)->String? {
        let clean=value.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else{return nil}
        guard clean.allSatisfy({asciiDigits.contains($0) || separators.contains($0)}) else{return nil}
        // A plus sign is only valid at the beginning, including for comparison.
        guard clean.dropFirst().contains("+")==false else{return nil}
        let digits=String(clean.filter{asciiDigits.contains($0)})
        guard !digits.isEmpty else{return nil}
        return digits
    }

    static func save(firstName:String,lastName:String,phone:String,
                     birthday:DateComponents?=nil) async -> PixelDeviceContactResult {
        let first=firstName.trimmingCharacters(in:.whitespacesAndNewlines)
        let last=lastName.trimmingCharacters(in:.whitespacesAndNewlines)
        let enteredNumber=phone.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !first.isEmpty || !last.isEmpty,
              enteredNumber.hasPrefix("+"),
              let digits=normalizedPhone(enteredNumber),
              (7...15).contains(digits.count),digits.first != "0"
        else{return .invalidContact}
        if Task.isCancelled{return .cancelled}

        // Do not prompt unless authorization has never been requested.
        if CNContactStore.authorizationStatus(for:.contacts) == .notDetermined {
            do {
                _ = try await CNContactStore().requestAccess(for:.contacts)
            } catch {
                return accessFailure(CNContactStore.authorizationStatus(for:.contacts))
            }
        }
        if Task.isCancelled{return .cancelled}

        return await withCheckedContinuation{continuation in
            queue.async{
                let result=performSave(first:first,last:last,number:"+"+digits,
                                       digits:digits,birthday:validatedBirthday(birthday))
                continuation.resume(returning:result)
            }
        }
    }

    private static func hasLimitedAccess(_ status:CNAuthorizationStatus)->Bool {
        if #available(iOS 18.0,*),status == .limited{return true}
        return false
    }

    private static func accessFailure(_ status:CNAuthorizationStatus)->PixelDeviceContactResult{
        if status == .denied{return .permissionDenied}
        if status == .restricted{return .permissionRestricted}
        if status == .notDetermined{return .cancelled}
        if hasLimitedAccess(status){return .limitedAccess}
        return .failed
    }

    private static func performSave(first:String,last:String,number:String,
                                    digits:String,birthday:DateComponents?)->PixelDeviceContactResult{
        let status=CNContactStore.authorizationStatus(for:.contacts)
        let limited=hasLimitedAccess(status)
        guard status == .authorized || limited else{return accessFailure(status)}
        do {
            let store=CNContactStore()
            // Use Apple's phone-specific predicate. Request JUST phone numbers
            // of the matching authorized contacts, not a contact list, names,
            // addresses, birthdays, photos, notes or any additional fields.
            let predicate=CNContact.predicateForContacts(matching:CNPhoneNumber(stringValue:number))
            let matches=try store.unifiedContacts(matching:predicate,
                                                 keysToFetch:[CNContactPhoneNumbersKey as CNKeyDescriptor])
            if matches.contains(where:{contact in
                contact.phoneNumbers.contains{
                    normalizedPhone($0.value.stringValue)==digits
                }
            }){
                return .alreadyExists
            }
            if !matches.isEmpty{
                // The OS may match an equivalent local number. Don't silently
                // treat it as exact or create a potentially duplicate contact.
                return .possibleMatch
            }
            if limited{
                // We can't know about an ungranted match, and shouldn't make
                // the user expand permission just to avoid a duplicate.
                return .limitedAccess
            }
            let latest=CNContactStore.authorizationStatus(for:.contacts)
            guard latest == .authorized else{return accessFailure(latest)}
            let contact=CNMutableContact()
            contact.givenName=first
            contact.familyName=last
            contact.phoneNumbers=[
                CNLabeledValue(label:CNLabelPhoneNumberMobile,value:CNPhoneNumber(stringValue:number))
            ]
            if let birthday{contact.birthday=birthday}
            let save=CNSaveRequest()
            save.add(contact,toContainerWithIdentifier:nil)
            // A single insert, no update/delete/merge requests by design.
            try store.execute(save)
            return .created
        }catch{
            return accessFailure(CNContactStore.authorizationStatus(for:.contacts))
        }
    }

    private static func validatedBirthday(_ components:DateComponents?)->DateComponents?{
        guard let components,let month=components.month,let day=components.day,
              (1...12).contains(month),(1...31).contains(day)
        else{return nil}
        let calendar=Calendar(identifier:.gregorian)
        let checkYear=components.year ?? 2000
        guard let date=calendar.date(from:DateComponents(year:checkYear,month:month,day:day)) else{return nil}
        let checked=calendar.dateComponents([.year,.month,.day],from:date)
        guard checked.year==checkYear,checked.month==month,checked.day==day else{return nil}
        // Preserve the optional year; never invent one in the Contacts entry.
        var result=DateComponents(year:components.year,month:month,day:day)
        result.calendar=calendar
        return result
    }
}
