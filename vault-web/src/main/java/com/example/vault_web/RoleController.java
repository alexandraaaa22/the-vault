package com.example.vault_web;

import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;

/** One page per role. {@link SecurityConfig} lets each role open only its own. */
@Controller
public class RoleController {

	private final RoleRepository roles;

	private final AuctionRepository auctions;

	public RoleController(RoleRepository roles, AuctionRepository auctions) {
		this.roles = roles;
		this.auctions = auctions;
	}

	@GetMapping("/admin")
	public String admin(Model model) {
		model.addAttribute("totals", roles.totals());
		model.addAttribute("recentBids", roles.recentBids());
		model.addAttribute("users", roles.users());
		return "admin";
	}

	@GetMapping("/curator")
	public String curator(Model model) {
		model.addAttribute("works", roles.catalogue());
		return "curator";
	}

	@GetMapping("/seller")
	public String seller(@AuthenticationPrincipal VaultUser user, Model model) {
		model.addAttribute("works", roles.sellerWorks(user.getUsername()));
		return "seller";
	}

	@GetMapping("/bidder")
	public String bidder(@AuthenticationPrincipal VaultUser user, Model model) {
		List<RoleRepository.BidderRow> mine = roles.bidderAuctions(user.getUsername());
		Set<Long> bidOn = mine.stream().map(RoleRepository.BidderRow::auctionId).collect(Collectors.toSet());
		model.addAttribute("mine", mine);
		model.addAttribute("others", auctions.findOpen().stream().filter(a -> !bidOn.contains(a.auctionId())).toList());
		return "bidder";
	}

}
