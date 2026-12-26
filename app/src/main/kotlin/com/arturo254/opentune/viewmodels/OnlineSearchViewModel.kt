/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */



package com.arturo254.opentune.viewmodels

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.AlbumItem
import com.arturo254.opentune.innertube.models.ArtistItem
import com.arturo254.opentune.innertube.models.PlaylistItem
import com.arturo254.opentune.innertube.models.SongItem
import com.arturo254.opentune.innertube.models.filterExplicit
import com.arturo254.opentune.innertube.models.filterVideo
import com.arturo254.opentune.innertube.pages.SearchSummary
import com.arturo254.opentune.innertube.pages.SearchSummaryPage
import com.arturo254.opentune.constants.HideExplicitKey
import com.arturo254.opentune.constants.HideVideoKey
import com.arturo254.opentune.models.ItemsPage
import com.arturo254.opentune.utils.dataStore
import com.arturo254.opentune.utils.get
import com.arturo254.opentune.utils.reportException
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltViewModel
class OnlineSearchViewModel
@Inject
constructor(
    @ApplicationContext val context: Context,
    savedStateHandle: SavedStateHandle,
) : ViewModel() {
    val query = savedStateHandle.get<String>("query")!!
    val filter = MutableStateFlow<YouTube.SearchFilter?>(null)
    var summaryPage by mutableStateOf<SearchSummaryPage?>(null)
    val viewStateMap = mutableStateMapOf<String, ItemsPage?>()

    private fun resolveCorrectedQuery(baseQuery: String, queries: List<String>): String {
        val topQuery = queries.firstOrNull { it.isNotBlank() } ?: return baseQuery
        if (topQuery.equals(baseQuery, ignoreCase = true)) return baseQuery
        val rawWords = baseQuery.lowercase().split(Regex("\\s+")).filter { it.isNotBlank() }
        val topWords = topQuery.lowercase().split(Regex("\\s+")).filter { it.isNotBlank() }
        val useCorrected =
            rawWords.size == topWords.size &&
                rawWords.indices.all { i ->
                    val w = rawWords[i]
                    w == topWords[i] || (w.length >= 4 && topWords[i].startsWith(w.take(3)))
                }
        return if (useCorrected) topQuery else baseQuery
    }

    init {
        viewModelScope.launch {
            filter.collect { filter ->
                if (filter == null) {
                    if (summaryPage == null) {
                        val sug = YouTube.searchSuggestions(query).getOrNull()
                        val searchQuery = resolveCorrectedQuery(query, sug?.queries.orEmpty())
                        val sugItems = sug?.recommendedItems.orEmpty()
                        YouTube.searchSummary(searchQuery)
                            .onSuccess { page ->
                                val enrichedSummaries = if (sugItems.isNotEmpty() && page.summaries.isNotEmpty()) {
                                    val first = page.summaries.first()
                                    val existingIds = page.summaries.flatMap { it.items }.map { it.id }.toSet()
                                    val missingSug = sugItems.filter { it.id !in existingIds }
                                    if (missingSug.isNotEmpty()) {
                                        listOf(SearchSummary(first.title, (missingSug + first.items).distinctBy { it.id })) + page.summaries.drop(1)
                                    } else page.summaries
                                } else page.summaries
                                summaryPage = SearchSummaryPage(enrichedSummaries)
                                    .filterExplicit(context.dataStore.get(HideExplicitKey, false))
                                    .filterVideo(context.dataStore.get(HideVideoKey, false))
                            }.onFailure {
                                reportException(it)
                            }
                    }
                } else {
                    if (viewStateMap[filter.value] == null) {
                        val sug = YouTube.searchSuggestions(query).getOrNull()
                        val searchQuery = resolveCorrectedQuery(query, sug?.queries.orEmpty())
                        val sugItems = sug?.recommendedItems.orEmpty().filter { item ->
                            when (filter) {
                                YouTube.SearchFilter.FILTER_SONG,
                                YouTube.SearchFilter.FILTER_VIDEO -> item is SongItem
                                YouTube.SearchFilter.FILTER_ALBUM -> item is AlbumItem
                                YouTube.SearchFilter.FILTER_ARTIST -> item is ArtistItem
                                YouTube.SearchFilter.FILTER_COMMUNITY_PLAYLIST,
                                YouTube.SearchFilter.FILTER_FEATURED_PLAYLIST -> item is PlaylistItem
                                else -> true
                            }
                        }
                        YouTube.search(searchQuery, filter)
                            .onSuccess { result ->
                                viewStateMap[filter.value] =
                                    ItemsPage(
                                        (sugItems + result.items)
                                            .distinctBy { it.id }
                                            .filterExplicit(
                                                context.dataStore.get(
                                                    HideExplicitKey,
                                                    false
                                                )
                                            ).filterVideo(context.dataStore.get(HideVideoKey, false)),
                                        result.continuation,
                                    )
                            }.onFailure {
                                reportException(it)
                            }
                    }
                }
            }
        }
    }

    fun loadMore() {
        val filter = filter.value?.value
        viewModelScope.launch {
            if (filter == null) return@launch
            val viewState = viewStateMap[filter] ?: return@launch
            val continuation = viewState.continuation
            if (continuation != null) {
                val searchResult =
                    YouTube.searchContinuation(continuation).getOrNull() ?: return@launch
                viewStateMap[filter] = ItemsPage(
                    (viewState.items + searchResult.items)
                        .distinctBy { it.id }
                        .filterExplicit(context.dataStore.get(HideExplicitKey, false))
                        .filterVideo(context.dataStore.get(HideVideoKey, false)),
                    searchResult.continuation
                )
            }
        }
    }
}
