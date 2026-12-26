package com.example.vault_web;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ModelAttribute;

/** Gives every page {@code me}, the logged-in user, or null for visitors. */
@ControllerAdvice
public class CurrentUserAdvice {

	@ModelAttribute("me")
	public VaultUser me(@AuthenticationPrincipal VaultUser user) {
		return user;
	}

}
