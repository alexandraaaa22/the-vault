package com.example.vault_web;

import jakarta.servlet.DispatcherType;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;

/** Who can open what. Visitors only see the list of open auctions. */
@Configuration(proxyBeanMethods = false)
public class SecurityConfig {

	@Bean
	SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
		return http
			.authorizeHttpRequests(requests -> requests
				.dispatcherTypeMatchers(DispatcherType.ERROR).permitAll()
				.requestMatchers("/", "/login", "/css/**", "/error").permitAll()
				.requestMatchers("/admin").hasRole("ADMIN")
				.requestMatchers("/curator").hasRole("CURATOR")
				.requestMatchers("/seller").hasRole("SELLER")
				.requestMatchers("/bidder").hasRole("BIDDER")
				.requestMatchers(HttpMethod.POST, "/auctions/*/bids").hasRole("BIDDER")
				.anyRequest().authenticated())
			.formLogin(login -> login
				.loginPage("/login")
				.successHandler((request, response, authentication) -> response.sendRedirect(
						request.getContextPath() + ((VaultUser) authentication.getPrincipal()).getHomePath())))
			.logout(logout -> logout.logoutSuccessUrl("/login?logout"))
			.build();
	}

	@Bean
	PasswordEncoder passwordEncoder() {
		return new Sha256PasswordEncoder();
	}

}
