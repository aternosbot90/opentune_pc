import SwiftUI

struct CommentsView: View {
    let palette: OpenTunePalette
    let videoId: String
    @Environment(\.dismiss) private var dismiss

    @State private var comments: [CommentItem] = []
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading comments...")
                        .tint(palette.primaryAccent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if comments.isEmpty {
                    Text("No comments available for this track.")
                        .foregroundColor(palette.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(comments) { c in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(c.author)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(palette.primaryAccent)
                                        Spacer()
                                        if !c.time.isEmpty {
                                            Text(c.time)
                                                .font(.system(size: 11))
                                                .foregroundColor(palette.textSecondary)
                                        }
                                    }
                                    Text(c.text)
                                        .font(.system(size: 14))
                                        .foregroundColor(palette.textPrimary)
                                    if !c.likes.isEmpty {
                                        Label(c.likes, systemImage: "hand.thumbsup")
                                            .font(.system(size: 11))
                                            .foregroundColor(palette.textSecondary)
                                    }
                                }
                                .padding(12)
                                .frostedCard(palette, cornerRadius: 12)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                comments = await OpenTuneAPI.shared.fetchComments(videoId: videoId)
                isLoading = false
            }
        }
    }
}
