import SwiftUI
import AppIntents

struct FavoriteBadge: View {
    let app: Favorite
    private let colors: [Color] = [.orange, .yellow, .green, .mint, .blue, .indigo, .purple, .pink]
    var body: some View {
        ZStack {
            if app == .calendar || app == .photos || app == .notes || app == .files {
                Color.white
            } else {
                LinearGradient(colors:[app.color.opacity(0.78), app.color],startPoint:.top,endPoint:.bottom)
            }
            switch app {
            case .calendar:
                VStack(spacing: -3) {
                    Text(Date.now.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size:10,weight:.bold)).foregroundStyle(.red)
                    Text(Date.now.formatted(.dateTime.day())).font(.system(size:29,weight:.light)).foregroundStyle(.black)
                }
            case .photos:
                ForEach(0..<8) { i in
                    Capsule().fill(colors[i].opacity(0.83)).frame(width: 12, height: 20)
                        .offset(y:-11).rotationEffect(.degrees(Double(i)*45))
                }
            case .notes:
                VStack(spacing:7) {
                    Color.yellow.frame(height:15)
                    ForEach(0..<3) { _ in Color.gray.opacity(0.38).frame(height:0.7) }
                    Spacer(minLength: 0)
                }
            case .weather:
                Image(systemName:app.icon).symbolRenderingMode(.multicolor).font(.system(size:27))
            case .files:
                Image(systemName:app.icon).font(.system(size:27)).foregroundStyle(.blue.gradient)
            default:
                Image(systemName:app.icon).font(.system(size:26,weight:.semibold)).foregroundStyle(.white)
            }
        }
        .frame(width:47,height:47).clipShape(.rect(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(.white.opacity(0.32),lineWidth:0.6))
        .shadow(color:.black.opacity(0.18),radius:2,y:2)
    }
}

// Snippets are rendered out of process. Every interactive element there uses an intent.
struct DrawerButton<Content:View>: View {
    let id: String
    let snippet: Bool
    let activate: (() -> Void)?
    let content: Content
    init(_ id:String, _ snippet:Bool, activate:(() -> Void)? = nil, @ViewBuilder content:()->Content) {
        self.id = id
        self.snippet = snippet
        self.activate = activate
        self.content = content()
    }
    var body: some View {
        Group {
            if snippet {
                if id == "car" || id == "back" {
                    Button(intent: SetDrawerPage(car:id == "car")) { content }
                } else {
                    Button(intent: OpenDrawerItem(item:id)) { content }
                }
            } else {
                Button {
                    if let activate { activate() } else { Launcher.shared.select(id) }
                } label: { content }
            }
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

struct FavoritesGrid: View {
    let snippet: Bool
    var body: some View {
        VStack(spacing:12) {
            ForEach(0..<2) { row in
                HStack(spacing:3) {
                    ForEach(0..<4) { col in
                        let app = Favorite.allCases[row*4+col]
                        DrawerButton(app.id, snippet) {
                            VStack(spacing:5) {
                                FavoriteBadge(app:app).accessibilityHidden(true)
                                Text(app.rawValue).font(.system(size:12,weight:.medium))
                                    .lineLimit(1).minimumScaleFactor(0.78)
                            }.frame(maxWidth:.infinity).contentShape(Rectangle())
                        }
                    }
                }
            }
        }
    }
}

private struct SceneButton: View {
    let command:Control
    let snippet:Bool
    var body: some View {
        DrawerButton(command.id,snippet) {
            HStack(spacing:6) {
                Image(systemName:command.symbol).font(.system(size:15,weight:.semibold))
                    .foregroundStyle(command == .lights ? Color.brown : Color.white)
                    .frame(width:32,height:32).background(command.tint.gradient,in:Circle())
                Text(command.title).font(.system(size:14,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }.padding(.horizontal,7).frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
            .background(.quaternary,in:Capsule()).contentShape(Capsule())
        }
    }
}

struct SceneRow: View {
    let controls: [Control]
    var body: some View {
        HStack(spacing:8) {
            ForEach(controls) { SceneButton(command:$0,snippet:false) }
        }
    }
}

struct FavoritesPanel: View {
    let snippet:Bool
    let showCar: (() -> Void)?
    var body: some View {
        VStack(spacing:18) {
            FavoritesGrid(snippet:snippet)
            HStack(spacing:10) {
                DrawerButton("car", snippet, activate:showCar) {
                    VStack(spacing:3) {
                        HStack {
                            Text("Tucson").font(.system(size:16,weight:.semibold))
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption.bold()).opacity(0.6)
                        }.padding(.horizontal,13)
                        Tucson().frame(height:62).accessibilityHidden(true)
                    }.frame(maxWidth:.infinity,minHeight:104)
                    .background(.quaternary,in:.rect(cornerRadius:23)).contentShape(Rectangle())
                }
                VStack(spacing:8) {
                    ForEach(Control.lighting) { SceneButton(command:$0,snippet:snippet) }
                }.frame(width:122)
            }
        }
    }
}

struct CarPanel: View {
    let snippet:Bool
    let back:(() -> Void)?
    var body: some View {
        VStack(spacing:14) {
            ZStack(alignment:.leading) {
                VStack(spacing:2) {
                    Text("Tucson").font(.system(size:21,weight:.semibold))
                    Text("2025  ·  Hampton Grey").font(.system(size:12)).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity)
                if snippet || back != nil {
                    DrawerButton("back",snippet,activate:back) {
                        Image(systemName:"chevron.left").font(.body.bold()).frame(width:44,height:44)
                            .background(.quaternary,in:Circle())
                    }.accessibilityLabel("Favorites")
                }
            }
            Tucson().frame(height: snippet ? 100 : 118)
            HStack(spacing:6) {
                ForEach(Control.car) { command in
                    DrawerButton(command.id, snippet) {
                        VStack(spacing:7) {
                            Image(systemName:command.symbol).font(.system(size:24,weight:.medium))
                                .foregroundStyle(command.tint)
                            Text(command.title).font(.system(size:13,weight:.semibold))
                        }.frame(maxWidth:.infinity,minHeight:77)
                        .background(.quaternary,in:.rect(cornerRadius:19)).contentShape(Rectangle())
                    }
                }
            }
        }
    }
}
