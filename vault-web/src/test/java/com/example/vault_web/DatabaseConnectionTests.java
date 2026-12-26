package com.example.vault_web;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.simple.JdbcClient;

/** Needs the oracle-db container to be running. */
@SpringBootTest
class DatabaseConnectionTests {

	@Autowired
	private JdbcClient jdbc;

	@Test
	void connectsAsApplicationAccount() {
		String user = jdbc.sql("SELECT SYS_CONTEXT('USERENV', 'SESSION_USER') FROM dual")
			.query(String.class)
			.single();
		assertThat(user).isEqualTo("VAULT_APP");
	}

	@Test
	void readsApplicationTables() {
		Integer auctions = jdbc.sql("SELECT COUNT(*) FROM auctions").query(Integer.class).single();
		assertThat(auctions).isPositive();
	}

}
