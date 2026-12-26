package com.example.vault_web;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.simple.JdbcClient;

/** Needs the oracle-db container, loaded with 05_artworks_data.sql. */
@SpringBootTest
class AuctionRepositoryTests {

	@Autowired
	private AuctionRepository auctions;

	@Autowired
	private JdbcClient jdbc;

	@Test
	void listsEachOpenAuctionOnce() {
		Integer expected = jdbc.sql("""
				SELECT COUNT(*) FROM auctions
				 WHERE status = 'OPEN' AND end_time > CAST(SYSTIMESTAMP AS TIMESTAMP)
				""").query(Integer.class).single();

		assertThat(auctions.findOpen()).hasSize(expected).isNotEmpty()
			.doesNotHaveDuplicates()
			.allSatisfy(a -> {
				assertThat(a.title()).isNotBlank();
				assertThat(a.startPrice()).isPositive();
				assertThat(a.endTime()).isNotNull();
				assertThat(a.highestBid() == null).isEqualTo(a.bidCount() == 0);
			});
	}

}
