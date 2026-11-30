import SwiftUI

/// One Quran position of a name (key "<nameId>:<surah>:<ayah>"), alone: the same card as the name page,
/// with its hidden mark and «إخفاء»/«إظهار», and a link to all the name's positions. Opened from the
/// «المخفيات» lists (owner 2026-11-30: a hidden position must open on itself, not on the whole name).
struct NamePositionView: View {
    @Environment(\.colorScheme) private var scheme
    let nameId: Int
    let surah: Int
    let ayah: Int

    var body: some View {
        let t = Theme(scheme)
        NameDetailLoader(id: nameId) { d in
            NamePositionContent(detail: d, surah: surah, ayah: ayah)
        }
        .namesScreen(NamesRepo.shared.card(nameId)?.name ?? "", t)
    }
}

private struct NamePositionContent: View {
    @Environment(\.colorScheme) private var scheme
    let detail: NameDetail
    let surah: Int
    let ayah: Int

    var body: some View {
        let t = Theme(scheme)
        let d = detail
        let verse = d.verses.first { $0.s == surah && $0.a == ayah }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(d.name).font(AppFont.serif(30)).foregroundStyle(t.gold)
                    if let v = verse {
                        Text("موضع واحد من مواضعه: \(v.surah) \(Num.fmt(v.a))")
                            .font(AppFont.sans(15)).foregroundStyle(t.muted)
                    }
                    NamesLink(.name(d.id, focus: verse?.i)) {
                        Text("كل مواضع الاسم ←").font(AppFont.sans(15, .medium)).foregroundStyle(t.gold)
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)

                if let v = verse {
                    VerseCardView(verse: v, nameId: d.id, nameLabel: d.name, terms: Arabic.nameTerms(d.name),
                                  needs: d.directNeedsByVerse()[v.i] ?? [])
                } else {
                    Text("لم يُعثر على هذا الموضع في مواضع الاسم.")
                        .font(AppFont.sans(16)).foregroundStyle(t.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .siteCard(t, padding: 20)
                }
            }
            .padding(16).padding(.bottom, 24)
        }
    }
}
