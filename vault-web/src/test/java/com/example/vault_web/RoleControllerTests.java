package com.example.vault_web;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestBuilders.formLogin;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.response.SecurityMockMvcResultMatchers.unauthenticated;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.redirectedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Map;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.test.web.servlet.MockMvc;

/** Login and role pages. Needs the oracle-db container with the data from the setup scripts. */
@SpringBootTest
@AutoConfigureMockMvc
class RoleControllerTests {

	private static final Map<String, String> PAGES = Map.of("user001", "/admin", "user002", "/curator", "user004",
			"/seller", "user014", "/bidder");

	@Autowired
	private MockMvc mvc;

	@Autowired
	private AccountRepository accounts;

	@ParameterizedTest
	@CsvSource({ "user001,Pw1,/admin", "user002,Pw2,/curator", "user004,Pw4,/seller", "user014,Pw14,/bidder" })
	void loginLandsOnTheRolePage(String username, String password, String page) throws Exception {
		mvc.perform(formLogin().user(username).password(password)).andExpect(redirectedUrl(page));
	}

	@Test
	void wrongPasswordOrUnknownUserIsRefused() throws Exception {
		mvc.perform(formLogin().user("user014").password("Pw15")).andExpect(unauthenticated())
			.andExpect(redirectedUrl("/login?error"));
		mvc.perform(formLogin().user("nobody").password("Pw1")).andExpect(unauthenticated())
			.andExpect(redirectedUrl("/login?error"));
	}

	@Test
	void eachRoleOpensOnlyItsOwnPage() throws Exception {
		for (String username : PAGES.keySet()) {
			for (String page : PAGES.values()) {
				mvc.perform(get(page).with(user(accounts.loadUserByUsername(username))))
					.andExpect(PAGES.get(username).equals(page) ? status().isOk() : status().isForbidden());
			}
		}
	}

	@Test
	void visitorsMustLogInExceptForTheAuctionList() throws Exception {
		mvc.perform(get("/")).andExpect(status().isOk())
			.andExpect(content().string(not(containsString("Place a bid"))));
		for (String page : new String[] { "/admin", "/curator", "/seller", "/bidder", "/profile", "/auctions/1" }) {
			mvc.perform(get(page)).andExpect(redirectedUrl("/login"));
		}
	}

	@Test
	void onlyBiddersSeeTheBidButton() throws Exception {
		for (String username : PAGES.keySet()) {
			var button = containsString("Place a bid");
			mvc.perform(get("/").with(user(accounts.loadUserByUsername(username))))
				.andExpect(content().string(username.equals("user014") ? button : not(button)));
		}
	}

	@Test
	void sellerSeesOnlyTheirOwnWorks() throws Exception {
		mvc.perform(get("/seller").param("user", "user005").with(user(accounts.loadUserByUsername("user004"))))
			.andExpect(content().string(containsString("Marcus Whitfield")))
			.andExpect(content().string(containsString("The Scream")))
			.andExpect(content().string(not(containsString("American Gothic"))));
	}

	@Test
	void numberIsShownInProfileAndToAdmin() throws Exception {
		mvc.perform(get("/profile").with(user(accounts.loadUserByUsername("user014"))))
			.andExpect(content().string(containsString("Bidder 14")));
		mvc.perform(get("/profile").with(user(accounts.loadUserByUsername("user004"))))
			.andExpect(content().string(not(containsString("Your number"))));
		mvc.perform(get("/admin").with(user(accounts.loadUserByUsername("user001"))))
			.andExpect(content().string(containsString("James Calloway")))
			.andExpect(content().string(containsString("Bidder 14")));
	}

}
