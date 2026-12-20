import SwiftUI
import WidgetKit

struct FaceEntry:TimelineEntry {
    let date:Date
    var music=false
    var event:Date?
    var symbol:String {music ? "waveform" : event != nil ? "calendar" : "square.stack.3d.up.fill"}
    var title:String {music ? "Music" : event != nil ? "Up next" : "Drawers"}
    var detail:String {
        if music {return "Recently playing"}
        if let event {return event.formatted(date:.omitted,time:.shortened)}
        return "Home · Car · Music"
    }
}
struct Clock:TimelineProvider {
    func placeholder(in context:Context)->FaceEntry {FaceEntry(date:.now)}
    func getSnapshot(in context:Context,completion:@escaping(FaceEntry)->Void){
        completion(context.isPreview ? placeholder(in:context) : entries()[0])
    }
    private func entries()->[FaceEntry] {
        let now=Date()
        let expiry=Date(timeIntervalSince1970:FaceSignal.read("music"))
        let events=FaceSignal.events(after:now)
        let music=(0.0...180).contains(expiry.timeIntervalSince(now))
        let changes=Set([now]+events+(music ? [expiry] : []))
        return changes.sorted().map { date in
            let playing=music && date<expiry
            return FaceEntry(date:date,music:playing,event:playing ? nil : events.first{$0>date})
        }
    }
    func getTimeline(in context:Context,completion:@escaping(Timeline<FaceEntry>)->Void){
        let entries=entries()
        let interval:Double=FaceSignal.read("calendar")==1 ? 1800 : 14400
        completion(Timeline(entries:entries,policy:.after(Date().addingTimeInterval(interval))))
    }
}

struct DrawersMedallion:View {
    let entry:FaceEntry
    @Environment(\.widgetRenderingMode) private var mode

    private func ink(_ top:Color,_ bottom:Color)->LinearGradient {
        LinearGradient(colors:mode == .fullColor ? [top,bottom] : [.white,.white],
                       startPoint:.top,endPoint:.bottom)
    }

    var body:some View {
        GeometryReader {geo in
            let d=min(geo.size.width,geo.size.height)
            ZStack {
                // Leave the face in control of the background in tinted modes.
                if mode == .fullColor {Circle().fill(.black)}
                if entry.music {
                    HStack(spacing:d*0.043) {
                        ForEach(Array([0.24,0.47,0.76,0.40,0.64,0.34,0.18].enumerated()),id:\.offset) { _,h in
                            Capsule().frame(width:d*0.084,height:d*h)
                        }
                    }.foregroundStyle(ink(Color(red:1,green:0.42,blue:0.56),Color(red:1,green:0.10,blue:0.29)))
                        .widgetAccentable()
                } else if let event=entry.event {
                    VStack(spacing:d*0.035) {
                        Image(systemName:"calendar").font(.system(size:d*0.36,weight:.bold))
                            .foregroundStyle(ink(Color(red:1,green:0.48,blue:0.3),.red)).widgetAccentable()
                        Text(event,style:.time).font(.system(size:d*0.27,weight:.bold,design:.rounded))
                            .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.55)
                            .frame(width:d*0.76).privacySensitive()
                    }
                } else {
                    VStack(spacing:d*0.060) {
                        RoundedRectangle(cornerRadius:d*0.105,style:.continuous)
                            .fill(ink(Color(red:0.35,green:0.93,blue:1),Color(red:0.07,green:0.67,blue:1)))
                            .overlay {
                                Image(systemName:"chevron.down")
                                    .font(.system(size:d*0.265,weight:.black))
                                    .blendMode(.destinationOut)
                            }
                        RoundedRectangle(cornerRadius:d*0.105,style:.continuous)
                            .fill(ink(Color(red:0.20,green:0.57,blue:1),Color(red:0.21,green:0.32,blue:1)))
                            .overlay {
                                Capsule().frame(width:d*0.27,height:d*0.068).blendMode(.destinationOut)
                            }
                    }.frame(width:d*0.79,height:d*0.675).compositingGroup().widgetAccentable()
                }
            }.frame(width:d,height:d).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
}

struct FaceView:View {
    let entry:FaceEntry
    @Environment(\.widgetFamily) var family
    var body:some View {
        Group {
            switch family {
            case .accessoryCircular:
                DrawersMedallion(entry:entry)
            case .accessoryCorner:
                Image(systemName:entry.symbol).widgetAccentable().widgetLabel {
                    Text(entry.event == nil ? entry.title : entry.detail).privacySensitive(entry.event != nil)
                }
            case .accessoryRectangular:
                HStack(spacing:8) {
                    DrawersMedallion(entry:entry).frame(width:40,height:40)
                    VStack(alignment:.leading) {
                        Text(entry.title).font(.headline)
                        Text(entry.detail).font(.caption2).lineLimit(1).minimumScaleFactor(0.7).privacySensitive(entry.event != nil)
                    }
                }
            default:
                Label(entry.event == nil ? entry.title : entry.detail,systemImage:entry.symbol).privacySensitive(entry.event != nil)
            }
        }.containerBackground(.clear,for:.widget)
            .widgetURL(URL(string:"drawers-watch://launch"))
            .accessibilityLabel("Open Drawers, \(entry.title)")
    }
}

@main struct DrawersFace:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"DrawersLauncher",provider:Clock()) {entry in FaceView(entry:entry)}
            .contentMarginsDisabled()
            .configurationDisplayName("Drawers")
            .description("Open controls, with optional Music and schedule hints.")
            .supportedFamilies([.accessoryCircular,.accessoryCorner,.accessoryInline,.accessoryRectangular])
    }
}
