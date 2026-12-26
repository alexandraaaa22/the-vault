package com.example.vault_web;

import static org.hamcrest.Matchers.containsString;
import static org.mockito.BDDMockito.given;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

/** Page rendering only; does not use the database. */
@WebMvcTest(AuctionController.class)
@Import(SecurityConfig.class)
class AuctionControllerTests {

	@Autowired
	private MockMvc mvc;

	@MockitoBean
	private AuctionRepository auctions;

	@MockitoBean
	private AccountRepository accounts;

	@Test
	void showsAuctionsWithAndWithoutBids() throws Exception {
		LocalDateTime end = LocalDateTime.of(2027, 1, 15, 18, 30);
		given(auctions.findOpen()).willReturn(List.of(
				new OpenAuction(1, "<b>Unsafe</b>", "Unknown artist", null, new BigDecimal("5000000"),
						new BigDecimal("1500000"), null, 0, end),
				new OpenAuction(2, "The Kiss", "Gustav Klimt", 1908, new BigDecimal("75000000"),
						new BigDecimal("22500000"), new BigDecimal("30000000"), 2, end)));

		mvc.perform(get("/"))
			.andExpect(status().isOk())
			.andExpect(content().string(containsString("&lt;b&gt;Unsafe&lt;/b&gt;")))
			.andExpect(content().string(containsString("1,500,000")))
			.andExpect(content().string(containsString("Starting price")))
			.andExpect(content().string(containsString("Gustav Klimt, 1908")))
			.andExpect(content().string(containsString("30,000,000")))
			.andExpect(content().string(containsString("2 bids")))
			.andExpect(content().string(containsString("15 Jan 2027, 18:30")));
	}

	@Test
	void showsMessageWhenNothingIsOpen() throws Exception {
		given(auctions.findOpen()).willReturn(List.of());
		mvc.perform(get("/"))
			.andExpect(status().isOk())
			.andExpect(content().string(containsString("There are no open auctions right now.")));
	}

}
