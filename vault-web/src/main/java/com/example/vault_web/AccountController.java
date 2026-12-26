package com.example.vault_web;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.GetMapping;

@Controller
public class AccountController {

	@GetMapping("/login")
	public String login(@AuthenticationPrincipal VaultUser user) {
		return user != null ? "redirect:" + user.getHomePath() : "login";
	}

	@GetMapping("/profile")
	public String profile() {
		return "profile";
	}

}
