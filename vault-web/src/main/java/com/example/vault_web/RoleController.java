package com.example.vault_web;

import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.server.ResponseStatusException;

/**
 * DRAFT: one page per role. There is no login yet, so anyone can open every page, and the
 * seller and bidder are chosen with {@code ?user=}. Once login exists, the user must come
 * from the session and each page must be restricted to its role.
 */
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
	public String seller(@RequestParam(required = false) String user, Model model) {
		String username = previewUser("SELLER", user, model);
		model.addAttribute("works", roles.sellerWorks(username));
		return "seller";
	}

	@GetMapping("/bidder")
	public String bidder(@RequestParam(required = false) String user, Model model) {
		String username = previewUser("BIDDER", user, model);
		List<RoleRepository.BidderRow> mine = roles.bidderAuctions(username);
		Set<Long> bidOn = mine.stream().map(RoleRepository.BidderRow::auctionId).collect(Collectors.toSet());
		model.addAttribute("mine", mine);
		model.addAttribute("others", auctions.findOpen().stream().filter(a -> !bidOn.contains(a.auctionId())).toList());
		return "bidder";
	}

	private String previewUser(String role, String requested, Model model) {
		List<RoleRepository.Person> people = roles.people(role);
		RoleRepository.Person person = people.stream()
			.filter(p -> requested == null || p.username().equals(requested))
			.findFirst()
			.orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND));
		model.addAttribute("people", people);
		model.addAttribute("person", person);
		return person.username();
	}

}
