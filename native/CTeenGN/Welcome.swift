import SwiftUI

// The first time the app opens: say hello, ask for a first name and grade, offer reminders. Three short steps.

struct WelcomeFlow: View {
    @Environment(Store.self) private var store
    @State private var step = 0
    @State private var name = ""
    @State private var grade = ""
    @State private var age: Int?
    @State private var gender = ""
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Where you are: three short bars.
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle().fill(i <= step ? Brand.aqua : Color.white.opacity(0.15)).frame(height: 4)
                }
            }
            .padding(.top, 12)
            .accessibilityHidden(true)

            Group {
                switch step {
                case 0: hello
                case 1: aboutYou
                default: reminders
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)
        }
        .padding(.horizontal, 24)
        .background(StampBackground())
        .interactiveDismissDisabled()
    }

    private func next() { withAnimation(.easeOut(duration: 0.25)) { step += 1 } }
    private func finish() { store.me.welcomed = true; store.welcomeDemoDone = true }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            if let logo = bundledImage("logo-mark") {
                Image(uiImage: logo).resizable().scaledToFit().frame(height: 110).padding(.leading, -10)
                    .accessibilityHidden(true)
            }
            Text("CTEEN").font(blockFont(30)).foregroundStyle(Brand.aqua).kerning(2).padding(.top, 18)
            Text("GREAT NECK").font(blockFont(64)).foregroundStyle(.white).padding(.top, -8)
                .minimumScaleFactor(0.7).lineLimit(1)
            Text("Chapter events, the rabbi's feed and challenges, in one place.")
                .font(.title3).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            SheetButton(title: "Get started", icon: "arrow.right") { next() }
                .padding(.bottom, 16)
        }
    }

    private var aboutYou: some View {
        let ready = ProfileFields.ready(name, grade) && ProfileExtras.ready(age, gender)
        return VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("WHO ARE YOU?").font(blockFont(44)).foregroundStyle(.white).padding(.top, 28)
                    Text("The rabbi sees your first name and grade on a list when you sign up for something. Age and boy or girl help him plan the right events.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.65)).padding(.top, 6)
                        .fixedSize(horizontal: false, vertical: true)
                    ProfileFields(name: $name, grade: $grade).padding(.top, 22)
                    ProfileExtras(age: $age, gender: $gender).padding(.top, 14)
                }
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            SheetButton(title: "Continue", icon: "arrow.right") {
                store.me.name = name.trimmingCharacters(in: .whitespaces)
                store.me.grade = grade
                store.me.age = age
                store.me.gender = gender
                next()
            }
            .disabled(!ready).opacity(ready ? 1 : 0.35)
            later("Skip for now") { next() }
        }
    }

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "bell.fill").font(.system(size: 30, weight: .bold)).foregroundStyle(Brand.ink)
                .frame(width: 68, height: 68).background(Brand.orange).padding(.top, 36)
            Text("DON'T MISS IT").font(blockFont(44)).foregroundStyle(.white).padding(.top, 18)
            VStack(alignment: .leading, spacing: 12) {
                point("A reminder the night before and an hour before events you signed up for.")
                point("A morning reminder for a challenge you joined.")
                point("You can turn them off any time on your account page.")
            }
            .padding(.top, 14)
            Spacer()
            SheetButton(title: asking ? "One moment…" : "Turn on reminders") {
                asking = true
                Task { await store.askNotify(); finish() }
            }
            .disabled(asking)
            later("Not now") { finish() }
        }
    }

    private func point(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Rectangle().fill(Brand.aqua).frame(width: 8, height: 8)
            Text(text).font(.body).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func later(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased()).font(blockFont(17)).foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity).frame(height: 48)
        }
        .buttonStyle(PressStyle())
        .padding(.bottom, 4)
    }
}
