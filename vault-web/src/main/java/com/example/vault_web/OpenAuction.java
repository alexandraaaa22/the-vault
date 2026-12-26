package com.example.vault_web;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** One row of the open auctions page. {@code creationYear} and {@code highestBid} may be null. */
public record OpenAuction(long auctionId, String title, String artist, Integer creationYear,
		BigDecimal estimatedValue, BigDecimal startPrice, BigDecimal highestBid, int bidCount,
		LocalDateTime endTime) {
}
