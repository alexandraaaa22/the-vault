package com.example.vault_web;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Repository;

/** Loads accounts from the USERS table for the login. */
@Repository
public class AccountRepository implements UserDetailsService {

	private final JdbcClient jdbc;

	public AccountRepository(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	@Override
	public VaultUser loadUserByUsername(String username) {
		return jdbc.sql("""
				SELECT u.user_id, u.username, u.full_name, u.email, u.password_hash, r.role_name, u.status
				  FROM users u
				  JOIN roles r ON r.role_id = u.role_id
				 WHERE u.username = :username
				""").param("username", username)
			.query((rs, row) -> new VaultUser(rs.getLong("user_id"), rs.getString("username"),
					rs.getString("full_name"), rs.getString("email"), rs.getString("password_hash"),
					rs.getString("role_name"), rs.getString("status")))
			.optional()
			.orElseThrow(() -> new UsernameNotFoundException("Unknown user"));
	}

}
