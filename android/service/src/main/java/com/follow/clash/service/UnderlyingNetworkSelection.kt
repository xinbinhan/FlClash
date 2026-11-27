package com.follow.clash.service

internal data class UnderlyingNetworkCandidate<T>(
    val network: T,
    val priority: Int,
    val validated: Boolean,
    val ready: Boolean = true,
)

internal fun <T> selectUnderlyingNetwork(
    candidates: List<UnderlyingNetworkCandidate<T>>,
    current: T? = null,
): T? =
    candidates.filter { it.ready }.minWithOrNull(
        compareBy<UnderlyingNetworkCandidate<T>> { !it.validated }
            .thenBy { it.priority }
            .thenBy { it.network != current },
    )?.network
