import SwiftUI

// Signing up for events, the "About you" form (first name and grade only), and the account page.

/// "I'M IN" on an event. Asks for a first name and grade the first time, then signs up on the chapter server.
/// Once you are in it says so; tapping it again offers "I'm out".
struct RSVPButton: View {
    let occ: Occurrence
    /// true: the full-width block at the bottom of the event page. false: the smaller one on a Home card.
    let wide: Bool
    /// On a Home card: where to send someone who hasn't given a name yet (the event page, which has the form).
    var needsName: (() -> Void)? = nil
    @Environment(Store.self) private var store
    @State private var busy = false
    @State private var asking = false
    @State private var name = ""
    @State private var grade = ""
    @State private var askOut = false
    @State private var problem: String?
    @State private var done = 0

    var body: some View {
        let going = store.isGoing(occ)
        let waiting = asking && !going && !ProfileFields.ready(name, grade)
        VStack(alignment: .leading, spacing: 10) {
            if asking && !going {
                // The name form opens right here, above the button, instead of in another pop-up.
                VStack(alignment: .leading, spacing: 10) {
                    Text("The rabbi sees your first name and grade on the list. That's all we ask for.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                    ProfileFields(name: $name, grade: $grade)
                }
                .transition(.opacity)
            }
            if let problem {
                Text(problem).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                if going { askOut = true }
                else if store.me.hasProfile { run(true) }
                else if asking {
                    store.me.name = name.trimmingCharacters(in: .whitespaces)
                    store.me.grade = grade
                    run(true)
                }
                else if let needsName { needsName() }
                else { withAnimation(.easeOut(duration: 0.2)) { asking = true } }
            } label: {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(Brand.ink) }
                    else if going { Image(systemName: "checkmark").font(.system(size: 16, weight: .black)) }
                    Text(going ? "YOU'RE IN" : asking ? "SAVE AND SIGN ME UP" : "I'M IN").font(blockFont(22))
                }
                .foregroundStyle(Brand.ink)
                .padding(.horizontal, wide ? 0 : 26)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: wide ? 54 : 50)
                .background(going ? Color.white : Brand.aqua)
            }
            .buttonStyle(PressStyle())
            .disabled(busy || waiting)
            .opacity(waiting ? 0.35 : 1)
            .accessibilityHint(going ? "Tap to take your name off the list" : "Signs you up")
            if wide, occ.event.showGoing == true, let n = store.goingCount[occ.rsvpKey], n > 0 {
                Text("\(n) GOING").font(blockFont(15)).foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity)
            }
        }
        .sensoryFeedback(.success, trigger: done)
        .confirmationDialog("Can't make it?", isPresented: $askOut, titleVisibility: .visible) {
            Button("I'm out", role: .destructive) { run(false) }
            Button("Keep my spot", role: .cancel) {}
        } message: {
            Text("This takes your name off the list for \(occ.event.title).")
        }
    }

    private func run(_ on: Bool) {
        busy = true
        Task {
            problem = await store.signup(occ, on: on)
            busy = false
            if problem == nil {
                if on {
                    done += 1
                    asking = false
                    store.flash("You're in", "\(occ.dayText.capitalized) · \(occ.event.title)")
                } else {
                    store.flash("You're off the list", occ.event.title, good: false)
                }
            }
        }
    }
}

/// The two things the app asks for: first name and grade. Sits inside a page, so signing up needs no extra pop-up.
struct ProfileFields: View {
    @Binding var name: String
    @Binding var grade: String
    @FocusState private var typing: Bool

    static func ready(_ name: String, _ grade: String) -> Bool {
        name.trimmingCharacters(in: .whitespaces).count >= 2 && !grade.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("FIRST NAME").font(blockFont(15)).foregroundStyle(Brand.aqua)
                TextField("", text: $name, prompt: Text("Your first name").foregroundStyle(.white.opacity(0.35)))
                    .font(.title3.weight(.semibold)).foregroundStyle(.white)
                    .textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled()
                    .submitLabel(.done).focused($typing)
                    .padding(.horizontal, 14).frame(height: 50)
                    .background(Brand.panel)
                    .overlay(alignment: .bottom) { Rectangle().fill(typing ? Brand.aqua : .white.opacity(0.15)).frame(height: 2) }
                    .onChange(of: name) { _, v in if v.count > 40 { name = String(v.prefix(40)) } }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("GRADE").font(blockFont(15)).foregroundStyle(Brand.aqua)
                HStack(spacing: 8) {
                    ForEach(Me.grades, id: \.self) { g in
                        let on = grade == g
                        Button { grade = g } label: {
                            Text("\(g)TH").font(blockFont(20))
                                .foregroundStyle(on ? Brand.ink : .white.opacity(0.75))
                                .frame(maxWidth: .infinity).frame(height: 46)
                                .background(on ? Brand.aqua : Brand.panel)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("\(g)th grade")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: grade)
            }
        }
    }
}

/// The rest of the sign-up, same as the Expo app: age, and boy or girl.
struct ProfileExtras: View {
    @Binding var age: Int?
    @Binding var gender: String

    static func ready(_ age: Int?, _ gender: String) -> Bool { age != nil && !gender.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("AGE").font(blockFont(15)).foregroundStyle(Brand.aqua)
                HStack(spacing: 6) {
                    ForEach(Me.ages, id: \.self) { a in
                        let on = age == a
                        Button { age = a } label: {
                            Text(a == 18 ? "18+" : "\(a)").font(blockFont(18))
                                .foregroundStyle(on ? Brand.ink : .white.opacity(0.75))
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(on ? Brand.aqua : Brand.panel)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(a == 18 ? "18 or older" : "\(a) years old")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: age)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("I'M A").font(blockFont(15)).foregroundStyle(Brand.aqua)
                HStack(spacing: 8) {
                    ForEach(["boy", "girl"], id: \.self) { g in
                        let on = gender == g
                        Button { gender = g } label: {
                            Text(g.uppercased()).font(blockFont(20))
                                .foregroundStyle(on ? Brand.ink : .white.opacity(0.75))
                                .frame(maxWidth: .infinity).frame(height: 46)
                                .background(on ? Brand.aqua : Brand.panel)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: gender)
            }
        }
    }
}

/// Your profile: first name, grade, age, and boy or girl.
struct AboutYouSheet: View {
    var title = "About you"
    var button = "Save"
    var then: () -> Void = {}
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var grade = ""
    @State private var age: Int?
    @State private var gender = ""

    var body: some View {
        let ready = name.trimmingCharacters(in: .whitespaces).count >= 2 && !grade.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title.uppercased()).font(blockFont(34)).foregroundStyle(.white)
                    Text("The rabbi sees your first name and grade on the sign-up list. Age and boy or girl help him plan the right events.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.trailing, 44)
                ProfileFields(name: $name, grade: $grade)
                ProfileExtras(age: $age, gender: $gender)
            }
            .padding(20)
            .padding(.top, 14)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SheetButton(title: button) {
                store.me.name = name.trimmingCharacters(in: .whitespaces)
                store.me.grade = grade
                store.me.age = age
                store.me.gender = gender
                Task { await store.syncProfile() }
                dismiss()
                then()
            }
            .opacity(ready ? 1 : 0.35)
            .disabled(!ready)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(Brand.night)
        }
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .onAppear { name = store.me.name; grade = store.me.grade; age = store.me.age; gender = store.me.gender ?? "" }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.night)
    }
}

/// The account page: who you are, what you signed up for, and a way to erase it.
struct AccountSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var edit = false
    @State private var openEvent: Occurrence?
    @State private var askDelete = false
    @State private var deleting = false
    @State private var problem: String?

    var body: some View {
        let me = store.me
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                Text("ACCOUNT").font(blockFont(34)).foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("You", Brand.aqua)
                    HStack(spacing: 14) {
                        Text(me.hasProfile ? String(me.name.prefix(1)).uppercased() : "?")
                            .font(blockFont(30)).foregroundStyle(Brand.ink)
                            .frame(width: 56, height: 56).background(Brand.aqua)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(me.hasProfile ? me.name.uppercased() : "NOT SET UP YET").font(blockFont(24)).foregroundStyle(.white)
                            Text(me.hasProfile ? me.about : "Add your first name and grade to sign up for events.")
                                .font(.subheadline).foregroundStyle(.white.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityElement(children: .combine)
                    Button { edit = true } label: {
                        Text(me.hasProfile ? "EDIT" : "SET UP").font(blockFont(18)).foregroundStyle(.white)
                            .padding(.horizontal, 18).frame(height: 40)
                            .overlay(Rectangle().strokeBorder(.white.opacity(0.7), lineWidth: 2))
                    }
                    .buttonStyle(PressStyle())
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("Your sign-ups", Brand.orange)
                    let mine = store.mySignups
                    if mine.isEmpty {
                        Text("Nothing yet. Tap I'M IN on an event and it shows up here.")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.6))
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                    } else {
                        ForEach(mine) { o in
                            Button { openEvent = o } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(o.event.title.uppercased()).font(blockFont(20)).foregroundStyle(.white)
                                            .lineLimit(2).multilineTextAlignment(.leading)
                                        Text(o.whenWhereLine).font(blockFont(15)).foregroundStyle(Brand.aqua)
                                            .lineLimit(1).minimumScaleFactor(0.8)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.35))
                                }
                                .padding(14)
                                .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("CTeen website", Brand.aqua)
                    WebsiteCard()
                    if store.me.portalIn == true {
                        Button { Task { await store.forgetWebsite() } } label: {
                            Text("SIGN OUT OF THE WEBSITE").font(blockFont(16)).foregroundStyle(.white.opacity(0.7))
                                .padding(.horizontal, 14).frame(height: 36)
                                .overlay(Rectangle().strokeBorder(.white.opacity(0.25), lineWidth: 2))
                        }
                        .buttonStyle(PressStyle())
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("Notifications", Brand.aqua)
                    NotifyCard()
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel("Your data", .white.opacity(0.5))
                    Text("Your profile stays on this phone. It goes to the chapter only on the sign-up lists and challenges you join. Your CTeen website login is kept by the website's own cookies on this phone.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                    Button { askDelete = true } label: {
                        HStack(spacing: 8) {
                            if deleting { ProgressView().tint(.white) }
                            Text("DELETE MY DATA").font(blockFont(18))
                        }
                        .foregroundStyle(Color(hex: 0xFF6B5E))
                        .padding(.horizontal, 18).frame(height: 40)
                        .overlay(Rectangle().strokeBorder(Color(hex: 0xFF6B5E).opacity(0.7), lineWidth: 2))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(deleting)
                }

                LeaderAccountRow()
            }
            .padding(20)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .sheet(isPresented: $edit) { AboutYouSheet() }
        .sheet(item: $openEvent) { EventSheet(occ: $0) }
        .confirmationDialog("Delete your data?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                deleting = true
                Task { problem = await store.deleteMyData(); deleting = false }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This takes you off every sign-up list, forgets your profile on this phone and signs you out of the CTeen website. It can't be undone.")
        }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
        .inAppLinks()
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.night)
    }
}

private struct SectionLabel: View {
    let text: String
    let color: Color
    init(_ text: String, _ color: Color) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(blockFont(16)).foregroundStyle(color).accessibilityAddTraits(.isHeader)
    }
}
