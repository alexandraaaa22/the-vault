package com.example.vault_web;

import java.util.List;
import java.util.Locale;

import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.userdetails.User;

/** The logged-in user. */
public class VaultUser extends User {

	private static final long serialVersionUID = 1L;

	private final long id;

	private final String fullName;

	private final String email;

	private final String role;

	public VaultUser(long id, String username, String fullName, String email, String passwordHash, String role,
			String status) {
		super(username, passwordHash, !"DISABLED".equals(status), true, true, !"LOCKED".equals(status),
				List.of(new SimpleGrantedAuthority("ROLE_" + role)));
		this.id = id;
		this.fullName = fullName;
		this.email = email;
		this.role = role;
	}

	/** For bidders, also the number other people see instead of their name. */
	public long getId() {
		return id;
	}

	public String getFullName() {
		return fullName;
	}

	public String getEmail() {
		return email;
	}

	/** ADMIN, CURATOR, SELLER or BIDDER. */
	public String getRole() {
		return role;
	}

	public boolean isBidder() {
		return "BIDDER".equals(role);
	}

	public boolean isAdmin() {
		return "ADMIN".equals(role);
	}

	/** The page this user lands on after logging in. */
	public String getHomePath() {
		return "/" + role.toLowerCase(Locale.ROOT);
	}

}
