package com.example.vault_web;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.flash;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.redirectedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.math.BigDecimal;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

/** Needs the oracle-db container with its data. Every bid placed here is rolled back. */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class BidControllerTests {

	@Autowired
	private MockMvc mvc;

	@Autowired
	private AuctionRepository auctions;

	@Autowired
	private BidRepository bids;

	@Autowired
	private AccountRepository accounts;

	@Autowired
	private JdbcClient jdbc;

	private OpenAuction auction;

	private BigDecimal price;

	@BeforeEach
	void pickAnOpenAuction() {
		auction = auctions.findOpen().getFirst();
		price = auction.highestBid() != null ? auction.highestBid() : auction.startPrice();
	}

	@Test
	void onlyAdminSeesBidderNames() throws Exception {
		BidRepository.Bid top = bids.findBids(auction.auctionId()).getFirst();
		for (String viewer : new String[] { "user002", "user004", top.bidderId() == 14 ? "user015" : "user014" }) {
			mvc.perform(get("/auctions/{id}", auction.auctionId()).with(user(account(viewer))))
				.andExpect(status().isOk())
				.andExpect(content().string(containsString("Bidder " + top.bidderId())))
				.andExpect(content().string(not(containsString(top.bidder()))));
		}
		mvc.perform(get("/auctions/{id}", auction.auctionId()).with(user(account("user001"))))
			.andExpect(status().isOk())
			.andExpect(content().string(containsString("Bidder " + top.bidderId())))
			.andExpect(content().string(containsString(top.bidder())))
			.andExpect(content().string(containsString("%,.2f".formatted(top.amount()))));
	}

	@Test
	void higherBidIsPlaced() throws Exception {
		BigDecimal amount = price.add(BigDecimal.ONE);
		bid(auction.auctionId(), "user014", "%,.2f".formatted(amount))
			.andExpect(redirectedUrl("/auctions/" + auction.auctionId()))
			.andExpect(flash().attribute("placed", true));

		BidRepository.Bid top = bids.findBids(auction.auctionId()).getFirst();
		assertThat(top.bidderId()).isEqualTo(account("user014").getId());
		assertThat(top.amount()).isEqualByComparingTo(amount);
	}

	@Test
	void equalBidIsRejected() throws Exception {
		assertRejected(auction.auctionId(), "user014", price.toPlainString(), "higher than the highest bid");
	}

	@Test
	void onlyBiddersCanBid() throws Exception {
		int before = bids.findBids(auction.auctionId()).size();
		String amount = price.add(BigDecimal.ONE).toPlainString();
		for (String other : new String[] { "user001", "user002", "user004" }) {
			mvc.perform(post("/auctions/{id}/bids", auction.auctionId()).with(user(account(other))).with(csrf())
				.param("amount", amount)).andExpect(status().isForbidden());
		}
		mvc.perform(post("/auctions/{id}/bids", auction.auctionId()).with(user(account("user014")))
			.param("amount", amount)).andExpect(status().isForbidden()); // no CSRF token
		assertThat(bids.findBids(auction.auctionId())).hasSize(before);
	}

	@Test
	void bidderCannotBidAsSomeoneElse() throws Exception {
		mvc.perform(post("/auctions/{id}/bids", auction.auctionId()).with(user(account("user014"))).with(csrf())
			.param("user", "user020").param("amount", price.add(BigDecimal.ONE).toPlainString()))
			.andExpect(flash().attribute("placed", true));
		assertThat(bids.findBids(auction.auctionId()).getFirst().bidderId()).isEqualTo(account("user014").getId());
	}

	@Test
	void closedAuctionRejectsBids() throws Exception {
		long closed = jdbc.sql("SELECT MIN(auction_id) FROM auctions WHERE status = 'CLOSED'")
			.query(Long.class).single();
		assertRejected(closed, "user014", "9999999999", "not open");
	}

	@Test
	void invalidAmountsAreRejected() throws Exception {
		for (String amount : new String[] { "abc", "-5", "1e9", "99999999999", "1.234", "" }) {
			assertRejected(auction.auctionId(), "user014", amount, "as a number");
		}
	}

	@Test
	void unknownAuctionIsNotFound() throws Exception {
		mvc.perform(get("/auctions/{id}", -1).with(user(account("user014")))).andExpect(status().isNotFound());
	}

	private VaultUser account(String username) {
		return accounts.loadUserByUsername(username);
	}

	private void assertRejected(long id, String user, String amount, String reason) throws Exception {
		int before = bids.findBids(id).size();
		bid(id, user, amount).andExpect(flash().attribute("error", containsString(reason)));
		assertThat(bids.findBids(id)).hasSize(before);
	}

	private org.springframework.test.web.servlet.ResultActions bid(long id, String username, String amount)
			throws Exception {
		return mvc.perform(post("/auctions/{id}/bids", id).with(user(account(username))).with(csrf())
			.param("amount", amount))
			.andExpect(status().is3xxRedirection());
	}

}
