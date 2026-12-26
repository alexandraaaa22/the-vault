package com.example.vault_web;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Locale;
import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

/** One auction with its bids, and placing a new bid. */
@Repository
public class BidRepository {

	/** {@code state} is Open, Scheduled or Closed; {@code creationYear} and {@code highestBid} may be null. */
	public record Auction(long auctionId, String title, String artist, Integer creationYear,
			BigDecimal estimatedValue, BigDecimal startPrice, BigDecimal highestBid, String state,
			LocalDateTime endTime) {
	}

	/** {@code bidder} is the full name: only administrators may see it. */
	public record Bid(long bidderId, String bidder, BigDecimal amount, LocalDateTime bidTime) {
	}

	/** The message is shown to the bidder. */
	public static class BidRejectedException extends RuntimeException {

		public BidRejectedException(String message) {
			super(message);
		}

	}

	private final JdbcClient jdbc;

	public BidRepository(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	public Optional<Auction> findAuction(long auctionId) {
		return jdbc.sql("""
				SELECT a.auction_id, w.title, w.artist, w.creation_year, w.estimated_value, a.start_price,
				       (SELECT MAX(b.amount) FROM bids b WHERE b.auction_id = a.auction_id) AS highest_bid,
				       CASE WHEN a.status = 'CLOSED' OR a.end_time <= CAST(SYSTIMESTAMP AS TIMESTAMP) THEN 'Closed'
				            WHEN a.status = 'SCHEDULED' OR a.start_time > CAST(SYSTIMESTAMP AS TIMESTAMP) THEN 'Scheduled'
				            ELSE 'Open' END AS state,
				       a.end_time
				  FROM auctions a
				  JOIN artworks w ON w.artwork_id = a.artwork_id
				 WHERE a.auction_id = :auction
				""").param("auction", auctionId).query(Auction.class).optional();
	}

	/** Highest first. */
	public List<Bid> findBids(long auctionId) {
		return jdbc.sql("""
				SELECT b.bidder_id, u.full_name AS bidder, b.amount, b.bid_time
				  FROM bids b
				  JOIN users u ON u.user_id = b.bidder_id
				 WHERE b.auction_id = :auction
				 ORDER BY b.amount DESC, b.bid_id
				""").param("auction", auctionId).query(Bid.class).list();
	}

	/**
	 * Locks the auction row first, so two people bidding at the same moment are checked one
	 * after the other and the second always sees the first one's bid.
	 */
	@Transactional
	public void placeBid(long auctionId, String username, BigDecimal amount) {
		BigDecimal startPrice = jdbc.sql("""
				SELECT start_price FROM auctions
				 WHERE auction_id = :auction AND status = 'OPEN'
				   AND start_time <= CAST(SYSTIMESTAMP AS TIMESTAMP)
				   AND end_time > CAST(SYSTIMESTAMP AS TIMESTAMP)
				   FOR UPDATE
				""").param("auction", auctionId).query(BigDecimal.class).optional()
			.orElseThrow(() -> new BidRejectedException("This auction is not open for bidding."));

		long bidderId = jdbc.sql("""
				SELECT u.user_id
				  FROM users u
				  JOIN roles r ON r.role_id = u.role_id
				 WHERE u.username = :username AND u.status = 'ACTIVE' AND r.role_name = 'BIDDER'
				""").param("username", username).query(Long.class).optional()
			.orElseThrow(() -> new BidRejectedException("Only active bidders can place bids."));

		BigDecimal highest = jdbc.sql("SELECT NVL(MAX(amount), 0) FROM bids WHERE auction_id = :auction")
			.param("auction", auctionId).query(BigDecimal.class).single();

		if (highest.signum() > 0 && amount.compareTo(highest) <= 0) {
			throw new BidRejectedException(String.format(Locale.ENGLISH, "Your bid must be higher than the highest bid, %,.2f.", highest));
		}
		if (amount.compareTo(startPrice) < 0) {
			throw new BidRejectedException(String.format(Locale.ENGLISH, "Your bid must be at least the starting price, %,.2f.", startPrice));
		}

		jdbc.sql("INSERT INTO bids (auction_id, bidder_id, amount) VALUES (:auction, :bidder, :amount)")
			.param("auction", auctionId)
			.param("bidder", bidderId)
			.param("amount", amount)
			.update();
	}

}
