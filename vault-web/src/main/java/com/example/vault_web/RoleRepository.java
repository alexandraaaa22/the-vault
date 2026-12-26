package com.example.vault_web;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

/** Read-only queries behind the admin, curator, seller and bidder pages. */
@Repository
public class RoleRepository {

	public record Totals(int users, int artworks, int openAuctions, int bids) {
	}

	/** Never includes the password hash. */
	public record UserRow(String username, String fullName, String email, String roleName, String status,
			LocalDateTime createdAt) {
	}

	public record Person(String username, String fullName) {
	}

	public record RecentBid(String title, String bidder, BigDecimal amount, LocalDateTime bidTime) {
	}

	/** {@code openUntil} is null when the work has no open auction. */
	public record CatalogueRow(String title, String artist, Integer creationYear, BigDecimal estimatedValue,
			String owner, LocalDateTime openUntil, int pastAuctions) {
	}

	/** {@code state} is Open, Scheduled, Closed or Not listed; the auction fields are null when not listed. */
	public record SellerRow(String title, String artist, Integer creationYear, BigDecimal estimatedValue,
			String state, BigDecimal startPrice, BigDecimal highestBid, int bidCount, LocalDateTime endTime) {
	}

	/** {@code standing} is Leading, Outbid, Won or Lost. */
	public record BidderRow(long auctionId, String title, String artist, Integer creationYear, BigDecimal myBid,
			BigDecimal highestBid, String standing, LocalDateTime endTime) {
	}

	private final JdbcClient jdbc;

	public RoleRepository(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	public Totals totals() {
		return jdbc.sql("""
				SELECT (SELECT COUNT(*) FROM users) AS users,
				       (SELECT COUNT(*) FROM artworks) AS artworks,
				       (SELECT COUNT(*) FROM auctions
				         WHERE status = 'OPEN' AND end_time > CAST(SYSTIMESTAMP AS TIMESTAMP)) AS open_auctions,
				       (SELECT COUNT(*) FROM bids) AS bids
				  FROM dual
				""").query(Totals.class).single();
	}

	public List<UserRow> users() {
		return jdbc.sql("""
				SELECT u.username, u.full_name, u.email, r.role_name, u.status, u.created_at
				  FROM users u
				  JOIN roles r ON r.role_id = u.role_id
				 ORDER BY u.user_id
				""").query(UserRow.class).list();
	}

	public List<RecentBid> recentBids() {
		return jdbc.sql("""
				SELECT w.title, u.full_name AS bidder, b.amount, b.bid_time
				  FROM bids b
				  JOIN auctions a ON a.auction_id = b.auction_id
				  JOIN artworks w ON w.artwork_id = a.artwork_id
				  JOIN users u ON u.user_id = b.bidder_id
				 ORDER BY b.bid_time DESC, b.bid_id DESC
				 FETCH FIRST 10 ROWS ONLY
				""").query(RecentBid.class).list();
	}

	public List<CatalogueRow> catalogue() {
		return jdbc.sql("""
				SELECT w.title, w.artist, w.creation_year, w.estimated_value, u.full_name AS owner,
				       (SELECT MAX(a.end_time) FROM auctions a
				         WHERE a.artwork_id = w.artwork_id AND a.status = 'OPEN'
				           AND a.end_time > CAST(SYSTIMESTAMP AS TIMESTAMP)) AS open_until,
				       (SELECT COUNT(*) FROM auctions a
				         WHERE a.artwork_id = w.artwork_id
				           AND (a.status = 'CLOSED'
				                OR a.end_time <= CAST(SYSTIMESTAMP AS TIMESTAMP))) AS past_auctions
				  FROM artworks w
				  JOIN users u ON u.user_id = w.owner_id
				 ORDER BY w.title, w.artwork_id
				""").query(CatalogueRow.class).list();
	}

	public List<Person> people(String roleName) {
		return jdbc.sql("""
				SELECT u.username, u.full_name
				  FROM users u
				  JOIN roles r ON r.role_id = u.role_id
				 WHERE r.role_name = :role
				 ORDER BY u.username
				""").param("role", roleName).query(Person.class).list();
	}

	public List<SellerRow> sellerWorks(String username) {
		return jdbc.sql("""
				SELECT w.title, w.artist, w.creation_year, w.estimated_value,
				       CASE WHEN a.auction_id IS NULL THEN 'Not listed'
				            WHEN a.status = 'CLOSED' OR a.end_time <= CAST(SYSTIMESTAMP AS TIMESTAMP) THEN 'Closed'
				            WHEN a.status = 'SCHEDULED' THEN 'Scheduled'
				            ELSE 'Open' END AS state,
				       a.start_price, b.highest_bid, NVL(b.bid_count, 0) AS bid_count, a.end_time
				  FROM artworks w
				  JOIN users u ON u.user_id = w.owner_id
				  LEFT JOIN auctions a ON a.artwork_id = w.artwork_id
				  LEFT JOIN (SELECT auction_id, MAX(amount) AS highest_bid, COUNT(*) AS bid_count
				               FROM bids GROUP BY auction_id) b ON b.auction_id = a.auction_id
				 WHERE u.username = :username
				 ORDER BY a.end_time DESC NULLS LAST, w.title
				""").param("username", username).query(SellerRow.class).list();
	}

	public List<BidderRow> bidderAuctions(String username) {
		return jdbc.sql("""
				SELECT t.auction_id, w.title, w.artist, w.creation_year, t.my_bid, t.highest_bid,
				       CASE WHEN a.status = 'OPEN' AND a.end_time > CAST(SYSTIMESTAMP AS TIMESTAMP)
				            THEN CASE WHEN t.my_bid = t.highest_bid THEN 'Leading' ELSE 'Outbid' END
				            ELSE CASE WHEN t.my_bid = t.highest_bid THEN 'Won' ELSE 'Lost' END
				       END AS standing,
				       a.end_time
				  FROM (SELECT b.auction_id, MAX(b.amount) AS highest_bid,
				               MAX(CASE WHEN u.username = :username THEN b.amount END) AS my_bid
				          FROM bids b
				          JOIN users u ON u.user_id = b.bidder_id
				         GROUP BY b.auction_id) t
				  JOIN auctions a ON a.auction_id = t.auction_id
				  JOIN artworks w ON w.artwork_id = a.artwork_id
				 WHERE t.my_bid IS NOT NULL
				 ORDER BY a.end_time DESC, t.auction_id
				""").param("username", username).query(BidderRow.class).list();
	}

}
