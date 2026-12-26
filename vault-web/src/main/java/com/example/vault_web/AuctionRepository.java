package com.example.vault_web;

import java.util.List;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
public class AuctionRepository {

	// The CAST keeps the comparison in the database's own time zone, like the stored times.
	private static final String OPEN_AUCTIONS = """
			SELECT a.auction_id, w.title, w.artist, w.creation_year, w.estimated_value,
			       a.start_price, a.end_time,
			       MAX(b.amount) AS highest_bid, COUNT(b.bid_id) AS bid_count
			  FROM auctions a
			  JOIN artworks w ON w.artwork_id = a.artwork_id
			  LEFT JOIN bids b ON b.auction_id = a.auction_id
			 WHERE a.status = 'OPEN'
			   AND a.end_time > CAST(SYSTIMESTAMP AS TIMESTAMP)
			 GROUP BY a.auction_id, w.title, w.artist, w.creation_year, w.estimated_value,
			          a.start_price, a.end_time
			 ORDER BY w.estimated_value DESC, a.auction_id
			""";

	private final JdbcClient jdbc;

	public AuctionRepository(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	public List<OpenAuction> findOpen() {
		return jdbc.sql(OPEN_AUCTIONS).query(OpenAuction.class).list();
	}

}
