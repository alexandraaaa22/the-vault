package com.example.vault_web;

import java.math.BigDecimal;
import java.util.List;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

/** What only curators can do: add works and put them up for auction. */
@Repository
public class CuratorRepository {

	/** A work that can be put up for auction. */
	public record FreeWork(long artworkId, String title, String artist) {
	}

	/** The message is shown to the curator. */
	public static class ListingRejectedException extends RuntimeException {

		public ListingRejectedException(String message) {
			super(message);
		}

	}

	private static final String NOT_ON_AUCTION = """
			NOT EXISTS (SELECT 1 FROM auctions a
			             WHERE a.artwork_id = w.artwork_id AND a.status IN ('OPEN', 'SCHEDULED')
			               AND a.end_time > CAST(SYSTIMESTAMP AS TIMESTAMP))
			""";

	private final JdbcClient jdbc;

	public CuratorRepository(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	public List<FreeWork> freeWorks() {
		return jdbc.sql("SELECT w.artwork_id, w.title, w.artist FROM artworks w WHERE " + NOT_ON_AUCTION
				+ " ORDER BY w.title, w.artwork_id").query(FreeWork.class).list();
	}

	/** {@code creationYear} may be null. */
	@Transactional
	public void addWork(String username, String title, String artist, Integer creationYear, BigDecimal estimate) {
		jdbc.sql("""
				INSERT INTO artworks (title, artist, creation_year, estimated_value, curator_id)
				VALUES (:title, :artist, :year, :estimate, :curator)
				""")
			.param("title", title)
			.param("artist", artist)
			.param("year", creationYear, java.sql.Types.NUMERIC)
			.param("estimate", estimate)
			.param("curator", curatorId(username))
			.update();
	}

	/**
	 * Opens the auction at once. Locks the artwork row first, so two curators cannot put the
	 * same work up at the same moment.
	 */
	@Transactional
	public void putUp(String username, long artworkId, BigDecimal startPrice, int days) {
		long curator = curatorId(username);
		jdbc.sql("SELECT artwork_id FROM artworks WHERE artwork_id = :artwork FOR UPDATE")
			.param("artwork", artworkId).query(Long.class).optional()
			.orElseThrow(() -> new ListingRejectedException("This work does not exist."));
		jdbc.sql("SELECT w.artwork_id FROM artworks w WHERE w.artwork_id = :artwork AND " + NOT_ON_AUCTION)
			.param("artwork", artworkId).query(Long.class).optional()
			.orElseThrow(() -> new ListingRejectedException("This work is already on auction."));

		jdbc.sql("""
				INSERT INTO auctions (artwork_id, start_price, start_time, end_time, status, curator_id)
				VALUES (:artwork, :price, SYSTIMESTAMP, SYSTIMESTAMP + NUMTODSINTERVAL(:days, 'DAY'), 'OPEN', :curator)
				""")
			.param("artwork", artworkId)
			.param("price", startPrice)
			.param("days", days)
			.param("curator", curator)
			.update();
	}

	private long curatorId(String username) {
		return jdbc.sql("""
				SELECT u.user_id
				  FROM users u
				  JOIN roles r ON r.role_id = u.role_id
				 WHERE u.username = :username AND u.status = 'ACTIVE' AND r.role_name = 'CURATOR'
				""").param("username", username).query(Long.class).optional()
			.orElseThrow(() -> new ListingRejectedException("Only active curators can do this."));
	}

}
