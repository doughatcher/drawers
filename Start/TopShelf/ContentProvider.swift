@preconcurrency import TVServices

// The extension has no home entitlements, credentials, network calls or device state.
final class ContentProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent(completionHandler: @escaping ((any TVTopShelfContent)?) -> Void) {
        let links = [("entrance","Front Door"), ("tucson","Tucson"),
                     ("living","Living Room"), ("game","Tic-tac-toe")]
        let cards = links.compactMap { key, label -> TVTopShelfSectionedItem? in
            guard let image = Bundle.main.url(forResource:key,withExtension:"png"),
                  let link = URL(string:"drawers-room://open/"+key) else {return nil}
            let item = TVTopShelfSectionedItem(identifier:key)
            item.title=label
            item.imageShape = .hdtv
            item.setImageURL(image,for:.screenScale1x)
            item.setImageURL(image,for:.screenScale2x)
            item.displayAction=TVTopShelfAction(url:link)
            item.playAction=item.displayAction
            return item
        }
        guard !cards.isEmpty else {completionHandler(nil);return}
        let section = TVTopShelfItemCollection(items:cards)
        section.title="Drawers"
        completionHandler(TVTopShelfSectionedContent(sections:[section]))
    }
}
