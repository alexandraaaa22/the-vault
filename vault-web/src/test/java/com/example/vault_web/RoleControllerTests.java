package com.example.vault_web;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.test.web.servlet.MockMvc;

/** Needs the oracle-db container, loaded with 05_artworks_data.sql and 06_artworks_activity.sql. */
@SpringBootTest
@AutoConfigureMockMvc
class RoleControllerTests {

	@Autowired
	private MockMvc mvc;

	@ParameterizedTest
	@CsvSource({ "/admin,Latest bids", "/curator,The full catalogue", "/seller,The Scream", "/bidder,Your bid" })
	void eachRoleHasItsOwnPage(String path, String expected) throws Exception {
		mvc.perform(get(path))
			.andExpect(status().isOk())
			.andExpect(content().string(containsString(expected)));
	}

	@Test
	void sellerSeesOnlyTheirOwnWorks() throws Exception {
		mvc.perform(get("/seller").param("user", "user004"))
			.andExpect(content().string(containsString("Marcus Whitfield")))
			.andExpect(content().string(containsString("The Scream")))
			.andExpect(content().string(not(containsString("American Gothic"))));
	}

	@Test
	void userWithAnotherRoleIsNotFound() throws Exception {
		mvc.perform(get("/seller").param("user", "user014")).andExpect(status().isNotFound());
	}

}
